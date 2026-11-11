// supabase/functions/send-notification/index.ts
// ✅ Fixed: Proper JSON syntax in FCM payload

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { GoogleAuth } from "https://esm.sh/google-auth-library@9.4.1";

// ============ CORS Headers ============
const corsHeaders = {
  "Access-Control-Allow-Origin": "*", // ⚠️ For production, restrict to your domain: "https://your-app.web.app"
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-internal-key, accept, origin",
  "Access-Control-Allow-Methods": "POST, OPTIONS, GET, PUT, DELETE",
  "Access-Control-Max-Age": "86400", // Cache preflight for 24 hours
};

// ============ Types ============
interface NotificationInput {
  title: string;
  body: string;
  imageUrl?: string | null;
  data?: Record<string, any>;
  userId?: string | null;
  type?: string;
  actionUrl?: string;
  sendPush?: boolean;
  fcmTokens?: string[];
}

interface NotificationResult {
  success: boolean;
  notificationId?: string;
  pushSent?: number;
  pushError?: string;
  error?: string;
}

// ============ Token Cache ============
let cachedFirebaseToken: { token: string; expiresAt: number } | null = null;
let cachedFcmToken: { token: string; expiresAt: number } | null = null;

// ============ Helpers ============

function formatPrivateKey(raw: string): string {
  return raw.replace(/\\n/g, "\n");
}

function validateAdmin(req: Request): string | null {
  const apiKey = req.headers.get("apikey");
  const adminKey = Deno.env.get("ADMIN_API_KEY");
  if (!apiKey || !adminKey || apiKey !== adminKey) return "Unauthorized: invalid or missing apikey header";
  return null;
}

async function safeJsonParse(res: Response): Promise<any> {
  const contentType = res.headers.get("content-type");
  if (contentType && contentType.includes("application/json")) {
    return await res.json();
  }
  const text = await res.text();
  if (text.startsWith("<!DOCTYPE") || text.startsWith("<html")) {
    throw new Error(`API returned HTML error page (Status ${res.status}). Check credentials/URL.`);
  }
  throw new Error(`API returned non-JSON (Status ${res.status}): ${text.substring(0, 150)}...`);
}

async function getFirebaseAccessToken(): Promise<string> {
  if (cachedFirebaseToken && cachedFirebaseToken.expiresAt > Date.now() + 300000) {
    return cachedFirebaseToken.token;
  }

  const privateKey = formatPrivateKey(Deno.env.get("FIREBASE_PRIVATE_KEY") || "");
  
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
    scopes: ["https://www.googleapis.com/auth/firebase.database", "https://www.googleapis.com/auth/cloud-platform", "https://www.googleapis.com/auth/datastore"],
  });

  const client = await auth.getClient();
  const tokenResponse = await client.getAccessToken();
  
  if (!tokenResponse.token) throw new Error("Failed to obtain Firebase access token");

  cachedFirebaseToken = { token: tokenResponse.token, expiresAt: Date.now() + 3540000 };
  return tokenResponse.token;
}

async function getFcmAccessToken(): Promise<string> {
  if (cachedFcmToken && cachedFcmToken.expiresAt > Date.now() + 300000) {
    return cachedFcmToken.token;
  }

  const privateKey = formatPrivateKey(Deno.env.get("FIREBASE_PRIVATE_KEY") || "");
  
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
    scopes: ["https://www.googleapis.com/auth/firebase.messaging"],
  });

  const client = await auth.getClient();
  const tokenResponse = await client.getAccessToken();
  
  if (!tokenResponse.token) throw new Error("Failed to obtain FCM access token");

  cachedFcmToken = { token: tokenResponse.token, expiresAt: Date.now() + 3540000 };
  return tokenResponse.token;
}

function objectToFirestoreFields(obj: Record<string, any>): Record<string, any> {
  const fields: Record<string, any> = {};
  for (const [key, value] of Object.entries(obj)) {
    if (value === null) fields[key] = { nullValue: null };
    else if (typeof value === "string") fields[key] = { stringValue: value };
    else if (typeof value === "number") fields[key] = { integerValue: Math.floor(value) };
    else if (typeof value === "boolean") fields[key] = { booleanValue: value };
    else if (Array.isArray(value)) fields[key] = { arrayValue: { values: value.map(v => ({ stringValue: String(v) })) } };
    else fields[key] = { mapValue: { fields: objectToFirestoreFields(value) } };
  }
  return fields;
}

async function saveNotificationToFirestore(accessToken: string, projectId: string, notification: NotificationInput): Promise<{ success: boolean; docId?: string; error?: string }> {
  const fields: Record<string, any> = {
    title: { stringValue: notification.title },
    body: { stringValue: notification.body },
    timestamp: { timestampValue: new Date().toISOString() },
    isRead: { booleanValue: false },
  };

  if (notification.imageUrl) fields.imageUrl = { stringValue: notification.imageUrl };
  if (notification.data) fields.data = { mapValue: { fields: objectToFirestoreFields(notification.data) } };
  if (notification.userId) fields.userId = { stringValue: notification.userId };
  else fields.userId = { nullValue: null };
  if (notification.type) fields.type = { stringValue: notification.type };
  if (notification.actionUrl) fields.actionUrl = { stringValue: notification.actionUrl };

  const url = `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents/notifications`;
  
  const res = await fetch(url, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Authorization": `Bearer ${accessToken}`,
    },
    body: JSON.stringify({ fields }),
  });

  try {
    const result = await safeJsonParse(res);
    if (!res.ok) return { success: false, error: result.error?.message || `HTTP ${res.status}` };
    const docId = result.name?.split("/").pop();
    return { success: true, docId };
  } catch (e: any) {
    return { success: false, error: e.message };
  }
}

async function getUserFcmTokens(accessToken: string, projectId: string, userId: string): Promise<string[]> {
  const url = `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents/users/${userId}`;
  
  const res = await fetch(url, {
    headers: { "Authorization": `Bearer ${accessToken}` },
  });

  try {
    const result = await safeJsonParse(res);
    if (!res.ok) return [];
    
    const fields = result.fields;
    const tokens: string[] = [];
    
    if (fields?.fcmToken?.stringValue) tokens.push(fields.fcmToken.stringValue);
    if (fields?.fcmTokens?.arrayValue?.values) {
      for (const val of fields.fcmTokens.arrayValue.values) {
        if (val.stringValue) tokens.push(val.stringValue);
      }
    }
    return tokens;
  } catch {
    return [];
  }
}


async function getAllFcmTokens(
  accessToken: string,
  projectId: string
): Promise<string[]> {
  const url = `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents/users`;

  const res = await fetch(url, {
    headers: { Authorization: `Bearer ${accessToken}` },
  });

  const data = await res.json();
  if (!data.documents) return [];

  const tokens: string[] = [];

  for (const doc of data.documents) {
    const fields = doc.fields;

    if (fields?.fcmToken?.stringValue) {
      tokens.push(fields.fcmToken.stringValue);
    }

    if (fields?.fcmTokens?.arrayValue?.values) {
      for (const val of fields.fcmTokens.arrayValue.values) {
        if (val.stringValue) tokens.push(val.stringValue);
      }
    }
  }

  return tokens;
}


/** Send push notification via FCM HTTP v1 API (Fixed JSON syntax) */
// ================== SEND FCM PUSH ==================
async function sendFcmPush(
  accessToken: string,
  projectId: string,
  tokens: string[],
  notification: NotificationInput
): Promise<{ success: boolean; sent: number; errors: string[] }> {
  
  if (tokens.length === 0) return { success: true, sent: 0, errors: [] };

  // ✅ Remove duplicates
  tokens = [...new Set(tokens)];

  const url = `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`;

  const results = {
    success: true,
    sent: 0,
    errors: [] as string[],
  };

  const invalidTokens: string[] = [];

  for (const token of tokens) {
    try {
      const payload = {
        message: {
          token: token,
          notification: {
            title: notification.title,
            body: notification.body,
            ...(notification.imageUrl && { image: notification.imageUrl }),
          },
          data: {
            ...(notification.data || {}),
            type: notification.type || "general",
            actionUrl: notification.actionUrl || "",
          },
          android: {
            priority: "high",
            notification: {
              channelId: "high_importance_channel",
              sound: "default",
            },
          },
          apns: {
            payload: {
              aps: {
                sound: "default",
                badge: 1,
              },
            },
          },
        },
      };

      const res = await fetch(url, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${accessToken}`,
        },
        body: JSON.stringify(payload),
      });

      const responseText = await res.text();

      let responseData: any;
      try {
        responseData = JSON.parse(responseText);
      } catch {
        responseData = { raw: responseText };
      }

      if (res.ok && responseData.name) {
        results.sent++;
      } else {
        const errorMsg = responseData.error?.message || responseText;

        // ✅ Detect invalid tokens
        if (
          errorMsg.includes("UNREGISTERED") ||
          errorMsg.includes("NotRegistered") ||
          errorMsg.includes("registration-token-not-registered")
        ) {
          invalidTokens.push(token);
        }

        results.errors.push(`Token ...${token.slice(-6)}: ${errorMsg}`);
      }
    } catch (e: any) {
      results.errors.push(`Token ...${token.slice(-6)}: ${e.message}`);
    }
  }

  // ✅ Cleanup invalid tokens
  if (invalidTokens.length > 0) {
    await removeInvalidTokens(accessToken, projectId, invalidTokens);
  }

  if (results.errors.length > 0 && results.sent === 0) {
    results.success = false;
  }

  return results;
}


async function removeInvalidTokens(
  accessToken: string,
  projectId: string,
  invalidTokens: string[]
) {
  if (invalidTokens.length === 0) return;

  console.log(`🧹 Removing ${invalidTokens.length} invalid tokens`);

  const baseUrl = `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents/users`;

  const res = await fetch(baseUrl, {
    headers: { Authorization: `Bearer ${accessToken}` },
  });

  const data = await res.json();
  if (!data.documents) return;

  for (const doc of data.documents) {
    const fields = doc.fields;
    const docName = doc.name;

    let tokens: string[] = [];

    if (fields?.fcmTokens?.arrayValue?.values) {
      tokens = fields.fcmTokens.arrayValue.values
        .map((v: any) => v.stringValue)
        .filter(Boolean);
    }

    const updatedTokens = tokens.filter(
      (t) => !invalidTokens.includes(t)
    );

    if (updatedTokens.length !== tokens.length) {
      const updateUrl = `https://firestore.googleapis.com/v1/${docName}?updateMask.fieldPaths=fcmTokens`;

      await fetch(updateUrl, {
        method: "PATCH",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          fields: {
            fcmTokens: {
              arrayValue: {
                values: updatedTokens.map((t) => ({
                  stringValue: t,
                })),
              },
            },
          },
        }),
      });

      console.log(`🧽 Cleaned user ${docName.split("/").pop()}`);
    }
  }
}




// ============ Main Handler ============
serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: corsHeaders });

  try {
    const authError = validateAdmin(req);
    if (authError) {
      return new Response(JSON.stringify({ error: authError }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const input: NotificationInput = await req.json();
    
    if (!input.title || !input.body) {
      return new Response(JSON.stringify({ error: "Missing required fields: title, body" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    console.log(`🔔 Creating notification: "${input.title}" for ${input.userId || "global"}`);

    const firestoreToken = await getFirebaseAccessToken();
    const projectId = Deno.env.get("FIREBASE_PROJECT_ID");
    if (!projectId) throw new Error("FIREBASE_PROJECT_ID not set");

    const firestoreResult = await saveNotificationToFirestore(firestoreToken, projectId, input);
    if (!firestoreResult.success) {
      throw new Error(`Failed to save to Firestore: ${firestoreResult.error}`);
    }
    console.log(`  ✓ Saved to Firestore (ID: ${firestoreResult.docId})`);

    let pushResult: { success: boolean; sent: number; errors: string[] } | null = null;
    
    if (input.sendPush !== false) {
      const fcmToken = await getFcmAccessToken();
      let tokens: string[] = [];

      if (input.fcmTokens && input.fcmTokens.length > 0) {
        tokens = input.fcmTokens;
      } else if (input.userId) {
          tokens = await getUserFcmTokens(firestoreToken, projectId, input.userId);
      } else {
          // ✅ Global notification
          tokens = await getAllFcmTokens(firestoreToken, projectId);
      }

      if (tokens.length > 0) {
        pushResult = await sendFcmPush(fcmToken, projectId, tokens, input);
        console.log(`  ✓ Push sent: ${pushResult.sent}/${tokens.length} tokens`);
        if (pushResult.errors.length > 0) {
          console.warn(`  ⚠ Push errors: ${pushResult.errors.join("; ")}`);
        }
      } else {
        console.log(`  ℹ No FCM tokens found for user ${input.userId}`);
      }
    }

    const result: NotificationResult = {
      success: true,
      notificationId: firestoreResult.docId,
      pushSent: pushResult?.sent ?? 0,
      ...(pushResult?.errors?.length && { pushError: pushResult.errors.join("; ") }),
    };

    return new Response(JSON.stringify(result), {
      status: 200,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });

  } catch (error: any) {
    console.error("💥 Notification error:", {
      message: error.message,
      stack: error.stack,
      name: error.name,
    });

    let statusCode = 500;
    let errorMessage = error.message || "Internal server error";
    
    if (errorMessage.includes("invalid_grant") || errorMessage.includes("authentication failed")) {
      statusCode = 401;
      errorMessage = "Firebase authentication failed - check service account credentials";
    } else if (errorMessage.includes("HTML error page")) {
      statusCode = 502;
      errorMessage = "Firebase API returned unexpected response - check credentials/URL";
    }

    return new Response(JSON.stringify({ error: errorMessage }), {
      status: statusCode,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});