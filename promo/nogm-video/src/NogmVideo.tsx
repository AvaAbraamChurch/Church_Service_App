import {
  AbsoluteFill,
  Sequence,
  interpolate,
  spring,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";
import { SCENE } from "./Root";

const C = {
  bg: "#003844",
  surface: "#004D56",
  primary: "#009CA6",
  gold: "#D3A34E",
  success: "#6FCF97",
  text: "#FFFFFF",
  muted: "rgba(255,255,255,0.7)",
  faint: "rgba(255,255,255,0.5)",
};
const FONT = "'Noto Naskh Arabic', 'Segoe UI', Tahoma, sans-serif";

const Caption: React.FC<{ title: string; sub?: string }> = ({ title, sub }) => {
  const f = useCurrentFrame();
  const o = interpolate(f, [0, 15], [0, 1], { extrapolateRight: "clamp" });
  return (
    <div style={{ position: "absolute", top: 120, left: 60, right: 60, textAlign: "center", opacity: o }}>
      <div style={{ fontSize: 76, fontWeight: 800, color: C.text, lineHeight: 1.3 }}>{title}</div>
      {sub && <div style={{ fontSize: 46, color: C.gold, marginTop: 16 }}>{sub}</div>}
    </div>
  );
};

const Card: React.FC<{ children: React.ReactNode; style?: React.CSSProperties }> = ({ children, style }) => (
  <div style={{ background: C.surface, borderRadius: 40, padding: 48, ...style }}>{children}</div>
);

const Scene: React.FC<{ children: React.ReactNode }> = ({ children }) => (
  <AbsoluteFill style={{ background: C.bg, direction: "rtl", fontFamily: FONT, color: C.text }}>{children}</AbsoluteFill>
);

/* 1 — path */
const labels = ["بداية الطريق", "المحطة الأولى", "المحطة التانية", "المحطة التالتة", "نجم الميلاد"];
const PathScene = () => {
  const f = useCurrentFrame();
  const progress = interpolate(f, [20, 220], [0, 100], { extrapolateRight: "clamp" });
  const reached = progress >= 100 ? 4 : Math.floor(progress / 25);
  return (
    <Scene>
      <Caption title="طريقك لنجم الميلاد ⭐" sub="كل نشاط بيقرّبك للنجمة" />
      <Card style={{ position: "absolute", top: 480, left: 80, right: 80 }}>
        <div style={{ fontSize: 52, fontWeight: 700, marginBottom: 30 }}>نجومك: {Math.round(progress)} / 100</div>
        {[4, 3, 2, 1, 0].map((i) => {
          const done = i <= reached;
          const cur = i === reached;
          const col = done ? (i === 4 ? C.gold : C.success) : C.faint;
          return (
            <div key={i}>
              <div style={{ display: "flex", alignItems: "center", gap: 28 }}>
                <div style={{
                  width: i === 4 ? 120 : 92, height: i === 4 ? 120 : 92, borderRadius: "50%",
                  border: `${cur ? 7 : 3}px solid ${col}`, background: done ? col + "30" : "transparent",
                  display: "flex", alignItems: "center", justifyContent: "center", fontSize: i === 4 ? 70 : 48,
                  boxShadow: i === 4 && done ? `0 0 70px ${C.gold}` : "none",
                }}>{i === 0 ? "⛰" : i === 4 ? "★" : "📍"}</div>
                <div style={{ fontSize: 46, color: done ? C.text : C.muted, fontWeight: cur ? 800 : 400 }}>{labels[i]}</div>
              </div>
              {i > 0 && <div style={{ width: 6, height: 56, background: i - 1 < reached || (i - 1 <= reached && done) ? C.success : "rgba(255,255,255,0.12)", margin: "0 43px" }} />}
            </div>
          );
        })}
      </Card>
    </Scene>
  );
};

/* 2 — hymns */
const hymns = ["لحن «تين ناي»", "لحن «ابؤرو»", "لحن «شيرية»", "لحن «ذوكصولوجية»"];
const HymnScene = () => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const stars = hymns.reduce((a, _, i) => a + (f > 40 + i * 50 ? 4 : 0), 0);
  return (
    <Scene>
      <Caption title="الخادم بيعلّم إنك حفظت اللحن" sub="وكل لحن بيدّيك نجوم وكوبونات" />
      <Card style={{ position: "absolute", top: 520, left: 80, right: 80 }}>
        {hymns.map((h, i) => {
          const s = spring({ frame: f - (40 + i * 50), fps, config: { damping: 12 } });
          const done = f > 40 + i * 50;
          return (
            <div key={i} style={{ display: "flex", alignItems: "center", gap: 28, padding: "30px 0", borderBottom: i < 3 ? `2px solid rgba(255,255,255,0.12)` : "none" }}>
              <div style={{ fontSize: 70, color: done ? C.success : C.faint, transform: `scale(${done ? 0.6 + 0.4 * s : 1})` }}>{done ? "✔" : "○"}</div>
              <div style={{ fontSize: 52, flex: 1 }}>{h}</div>
              <div style={{ fontSize: 40, color: C.muted }}>٤ نجمة · ٢ كوبون</div>
            </div>
          );
        })}
        <div style={{ fontSize: 56, color: C.gold, fontWeight: 800, marginTop: 36, textAlign: "center" }}>⭐ {stars} نجمة</div>
      </Card>
    </Scene>
  );
};

/* 3 — quiz */
const QuizScene = () => {
  const f = useCurrentFrame();
  const secs = Math.max(0, 60 - Math.floor(f / 3.2));
  const clock = `${String(Math.floor(secs / 60)).padStart(2, "0")}:${String(secs % 60).padStart(2, "0")}`;
  const sel = f > 90 ? 1 : -1;
  const result = f > 150;
  const s = spring({ frame: f - 150, fps: 30, config: { damping: 10 } });
  return (
    <Scene>
      <Caption title="مسابقة الأسبوع" sub="الوقت بيتحسب من السيرفر — والأسرع بياخد بونص" />
      {!result ? (
        <>
          <div style={{ position: "absolute", top: 520, left: 80, right: 80, background: secs <= 10 ? "#B3402F" : C.surface, borderRadius: 40, padding: 36, textAlign: "center", fontSize: 100, fontWeight: 800 }}>⏱ {clock}</div>
          <Card style={{ position: "absolute", top: 760, left: 80, right: 80 }}>
            <div style={{ fontSize: 54, fontWeight: 700, marginBottom: 30 }}>١. مين اللي ولد في بيت لحم؟</div>
            {["يوحنا المعمدان", "السيد المسيح", "موسى النبي"].map((o, i) => (
              <div key={i} style={{ fontSize: 50, padding: "22px 0", display: "flex", gap: 24, color: sel === i ? C.gold : C.muted }}>
                <span>{sel === i ? "◉" : "○"}</span>{o}
              </div>
            ))}
          </Card>
        </>
      ) : (
        <Card style={{ position: "absolute", top: 560, left: 80, right: 80, textAlign: "center", transform: `scale(${0.7 + 0.3 * s})` }}>
          <div style={{ fontSize: 80, fontWeight: 800, color: C.gold, border: `6px solid ${C.gold}`, borderRadius: 40, padding: 36 }}>أنت الأول! 🌟</div>
          <div style={{ fontSize: 90, fontWeight: 800, marginTop: 50 }}>٥ من ٥</div>
          <div style={{ fontSize: 54, marginTop: 24 }}>١٢ نجمة ⭐ · ٦ كوبون 🎟️</div>
        </Card>
      )}
    </Scene>
  );
};

/* 4 — attendance */
const AttendScene = () => {
  const f = useCurrentFrame();
  const nights = ["سهرة كيهك ١", "سهرة كيهك ٢", "سهرة كيهك ٣"];
  const eo = interpolate(f, [150, 175], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <Scene>
      <Caption title="حضور سهرات كيهك" sub="وقداس العيد بيظهر لما الأدمن يفعّله" />
      <Card style={{ position: "absolute", top: 520, left: 80, right: 80 }}>
        {nights.map((n, i) => (
          <div key={i} style={{ display: "flex", gap: 28, alignItems: "center", padding: "30px 0", fontSize: 54 }}>
            <span style={{ fontSize: 70, color: f > 30 + i * 35 ? C.success : C.faint }}>{f > 30 + i * 35 ? "✔" : "○"}</span>{n}
          </div>
        ))}
        <div style={{ opacity: eo, display: "flex", gap: 28, alignItems: "center", padding: "30px 0", fontSize: 54, borderTop: `2px solid ${C.gold}`, color: C.gold }}>
          <span style={{ fontSize: 70 }}>{f > 210 ? "✔" : "○"}</span>قداس العيد
        </div>
      </Card>
    </Scene>
  );
};

/* 5 — badge */
const BadgeScene = () => {
  const f = useCurrentFrame();
  const s = spring({ frame: f - 60, fps: 30, config: { damping: 9 } });
  return (
    <Scene>
      <Caption title="وصلت للنجمة؟" sub="وسام «نجم الميلاد» في بروفايلك" />
      <Card style={{ position: "absolute", top: 560, left: 80, right: 80 }}>
        <div style={{ fontSize: 52, fontWeight: 700, marginBottom: 30 }}>الأوسمة</div>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 20, background: "rgba(255,255,255,0.1)", borderRadius: 60, padding: "24px 44px", fontSize: 54, transform: `scale(${s})`, transformOrigin: "right center" }}>
          <span style={{ color: C.gold, fontSize: 70 }}>★</span>نجم الميلاد
        </div>
      </Card>
    </Scene>
  );
};

/* 6 — coupons */
const CouponScene = () => {
  const f = useCurrentFrame();
  const n = Math.round(interpolate(f, [10, 120], [0, 48], { extrapolateRight: "clamp" }));
  const paid = f > 170;
  return (
    <Scene>
      <Caption title="كوبونات مع كل نشاط" sub="بتاخدها في آخر الموسم — كل الأطفال" />
      <Card style={{ position: "absolute", top: 560, left: 80, right: 80, textAlign: "center" }}>
        <div style={{ fontSize: 56, color: C.gold, fontWeight: 700 }}>كوبونات هتاخدها في آخر الموسم: {n}</div>
        <div style={{ fontSize: 80, marginTop: 50, fontWeight: 800, color: paid ? C.success : C.faint }}>{paid ? "✔ تم الصرف 🎉" : "…"}</div>
      </Card>
    </Scene>
  );
};

export const NogmVideo: React.FC = () => (
  <>
    {[PathScene, HymnScene, QuizScene, AttendScene, BadgeScene, CouponScene].map((S, i) => (
      <Sequence key={i} from={i * SCENE} durationInFrames={SCENE}>
        <S />
      </Sequence>
    ))}
  </>
);
