import { serve } from "https://deno.land/std@0.168.0/http/server.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// 🔐 Cache access token to avoid regenerating on every request
let cachedToken: { token: string; expiresAt: number } | null = null;

/**
 * Gets Firebase OAuth2 access token using google-auth-library
 */
async function getAccessToken(): Promise<string> {
  // Return cached token if still valid (with 5-min buffer)
  if (cachedToken && cachedToken.expiresAt > Date.now() + 300000) {
    return cachedToken.token;
  }

  // Dynamically import google-auth-library (esm.sh version compatible with Deno)
  const { GoogleAuth } = await import("https://esm.sh/google-auth-library@9.4.1");

  // Reconstruct service account from env vars
  const privateKey = (Deno.env.get("FIREBASE_PRIVATE_KEY") || "")
    .replace(/\\n/g, "\n");

  const auth = new GoogleAuth({
    credentials: {
      type: Deno.env.get("FIREBASE_SERVICE_ACCOUNT_TYPE"),
      project_id: Deno.env.get("FIREBASE_PROJECT_ID"),
      private_key_id: Deno.env.get("FIREBASE_PRIVATE_KEY_ID"),
      private_key: privateKey,
      client_email: Deno.env.get("FIREBASE_CLIENT_EMAIL"),
      client_id: Deno.env.get("FIREBASE_CLIENT_ID"),
      auth_uri: Deno.env.get("FIREBASE_AUTH_URI"),
      token_uri: Deno.env.get("FIREBASE_TOKEN_URI"),
      auth_provider_x509_cert_url: Deno.env.get("FIREBASE_AUTH_PROVIDER_X509_CERT_URL"),
      client_x509_cert_url: Deno.env.get("FIREBASE_CLIENT_X509_CERT_URL"),
      universe_domain: Deno.env.get("FIREBASE_UNIVERSE_DOMAIN"),
    },
    scopes: ["https://www.googleapis.com/auth/firebase.database", "https://www.googleapis.com/auth/cloud-platform"],
  });

  const client = await auth.getClient();
  const tokenResponse = await client.getAccessToken();
  
  if (!tokenResponse.token) {
    throw new Error("Failed to obtain access token");
  }

  // Cache token (expires in ~1 hour, subtract 1 min buffer)
  cachedToken = {
    token: tokenResponse.token,
    expiresAt: Date.now() + 3540000, // 59 minutes
  };

  return tokenResponse.token;
}

/**
 * Gets user UID by email via Firebase REST API
 */
async function getUserByEmail(email: string): Promise<string> {
  const accessToken = await getAccessToken();
  const projectId = Deno.env.get("FIREBASE_PROJECT_ID");
  
  const response = await fetch(
    `https://identitytoolkit.googleapis.com/v1/projects/${projectId}/accounts:lookup`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": `Bearer ${accessToken}`,
      },
      body: JSON.stringify({ email: [email] }),
    }
  );

  const result = await response.json();
  if (!response.ok || !result.users?.[0]?.localId) {
    throw new Error(result.error?.message || "User not found");
  }
  
  return result.users[0].localId;
}

/**
 * Resets password via Firebase Identity Toolkit REST API
 */
async function resetPasswordViaRestApi(uid: string, newPassword: string): Promise<void> {
  const accessToken = await getAccessToken();
  const projectId = Deno.env.get("FIREBASE_PROJECT_ID");
  
  const response = await fetch(
    `https://identitytoolkit.googleapis.com/v1/projects/${projectId}/accounts:update`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": `Bearer ${accessToken}`,
      },
      body: JSON.stringify({
        localId: uid,
        password: newPassword,
      }),
    }
  );

  const result = await response.json();
  if (!response.ok) {
    throw new Error(result.error?.message || `Firebase API error: ${response.statusText}`);
  }
}

/**
 * Generates a secure random password
 */
function generatePassword(length = 8): string {
  const numbers = "0123456789";
  const specialChars = "!@#$%^&*";
  const allChars = numbers + specialChars + "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
  
  let password = "";
  password += numbers.charAt(Math.floor(Math.random() * numbers.length));
  password += specialChars.charAt(Math.floor(Math.random() * specialChars.length));
  password += "ABCDEFGHIJKLMNOPQRSTUVWXYZ".charAt(Math.floor(Math.random() * 26));
  
  for (let i = password.length; i < length; i++) {
    password += allChars.charAt(Math.floor(Math.random() * allChars.length));
  }
  
  // Fisher-Yates shuffle
  const chars = password.split("");
  for (let i = chars.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [chars[i], chars[j]] = [chars[j], chars[i]];
  }
  return chars.join("");
}

/**
 * Validates admin access via API key header
 */
function validateAdmin(req: Request): boolean {
  const apiKey = req.headers.get("apikey");
  const adminKey = Deno.env.get("ADMIN_API_KEY");
  return !!(apiKey && adminKey && apiKey === adminKey);
}

serve(async (req) => {
  // Handle CORS preflight
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }

  try {
    // 🔒 Validate admin authentication
    if (!validateAdmin(req)) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" }
      });
    }

    const { email, uid, newPassword, autoGenerate = true } = await req.json();

    if (!email && !uid) {
      return new Response(JSON.stringify({ error: "Email or UID required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" }
      });
    }

    // Resolve UID if email provided
    let targetUid = uid;
    if (!targetUid && email) {
      targetUid = await getUserByEmail(email);
    }

    // Generate or use provided password
    const finalPassword = newPassword || (autoGenerate ? generatePassword() : null);
    if (!finalPassword) {
      return new Response(JSON.stringify({ error: "Password required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" }
      });
    }

    // 🔐 Reset password via Firebase REST API
    await resetPasswordViaRestApi(targetUid, finalPassword);

    // ✅ Return success
    const isDev = Deno.env.get("ENV") === "development";
    
    return new Response(
      JSON.stringify({
        success: true,
        uid: targetUid,
        email: email || null,
        message: "Firebase password reset successfully",
        ...(isDev && { newPassword: finalPassword })
      }),
      {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" }
      }
    );

  } catch (error: any) {
    console.error("Firebase password reset error:", {
      message: error.message,
      stack: error.stack,
      name: error.name,
    });
    
    let statusCode = 500;
    let errorMessage = error.message || "Internal server error";
    
    if (errorMessage.includes("User not found")) {
      statusCode = 404;
    } else if (errorMessage.includes("invalid_grant") || errorMessage.includes("authentication failed")) {
      statusCode = 401;
      errorMessage = "Firebase authentication failed - check service account credentials";
    } else if (errorMessage.includes("PASSWORD_TOO_WEAK")) {
      statusCode = 400;
      errorMessage = "Password does not meet Firebase security requirements (min 6 chars)";
    }

    return new Response(
      JSON.stringify({ error: errorMessage }),
      {
        status: statusCode,
        headers: { ...corsHeaders, "Content-Type": "application/json" }
      }
    );
  }
});