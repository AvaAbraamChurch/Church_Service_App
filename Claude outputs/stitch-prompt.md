# Stitch prompt — Church kids' app (Arabic, RTL, mobile)

Paste everything below the line into Stitch. Generate mobile (390×844), Arabic copy, RTL.

---

## Role & goal
Act as a senior product designer. Design a complete, cohesive, professional **mobile app UI** for a Coptic Orthodox church kids' ministry app ("برنامج أبناء الملك", ages 6–15, plus servants and priests). The app must feel warm, trustworthy and playful for children, yet clean and efficient for servants and admins. Design **every screen listed below as one system** (same colors, type, spacing, components) so it looks like one product, not separate pages.

## Language & layout
- Primary language **Arabic (Egyptian-friendly, simple wording), full RTL**. Back arrows point right, chevrons point left, progress fills from right to left, numbers are Western digits where shown.
- Font: **Alexandria** (Arabic + Latin). Weights 400 / 600 / 700. Sizes: display 28, title 22, section 16–18, body 14–16, caption 12.
- Minimum touch target 48 px, body text ≥ 14 px, contrast WCAG AA.

## Visual identity (use these exact tokens)
- Ground: deep teal `#003844`; raised surface `#004D56`; main brand teal `#009CA6`; darker brand `#00727A`; light content sheet `#7ECFD0` (soft teal) and near-white `#E6FAF6`.
- Gradient used on big backgrounds and the side drawer: top-right `#003844` → `#00727A` → bottom-left `#009CA6`, with a very faint 40 % opacity decorative pattern (subtle arabesque/cross lines).
- Single accent **gold `#D3A34E`** (dark gold `#B97C3A`) — used sparingly for the flagship item, key numbers, active states and the star.
- State: success sage-green `#6FCF97`, warning `#B97C3A`, danger/festive red `#E63946`, info `#2FB5BF`.
- Text on dark: white, 70 % white (secondary), 50 % white (hint). Text on light sheets: `#003844` and `#4A5B60`.
- Bible reading page only: warm off-white `#FBFAF5` with ink `#1F2A2E`.
- Shapes: cards radius 20, tiles 16, buttons 12, chips fully rounded, top sheet radius 28. Soft glow shadows tinted with the card's own color (never plain grey).
- **Glassmorphism** for menus, tabs and tiles on the dark gradient: white 10 %→5 % gradient fill, 1 px white 10–20 % border, background blur 14, radius 16. Icon squares 50×50, radius 12, with a two-color gradient and a tinted shadow.
- Iconography: rounded-outline icon set, 24 px, white on colored gradient squares. Decorative church touches (cross ✛ divider, star, lamp) used lightly.

## Core components (design these once, reuse everywhere)
1. **Activity card**: full-width, radius 20, gradient of its base color, 60 px circular icon medallion (white 18 % fill, white 30 % ring), title 22 bold white, subtitle with small clock icon, chevron on the left. Variants: flagship gold, standard teal, "coming soon" muted with a "قريباً" pill, festive red (seasonal).
2. **Section header**: title + thin gold fading rule + ✛.
3. **Glass tile / menu row**: gradient icon square, title 16 bold, subtitle 12 at 70 %, chevron.
4. **Glass segmented tabs**: dark frosted pill container; selected segment lighter glass with gold outline.
5. **Header block**: servant/service name in gold, "مرحبا بك", user name 28 bold white, role chip (outlined gold pill), circular avatar with gold ring, menu button.
6. **Bottom navigation**: light mint bar with a raised circular teal home button in the center notch; icons: chat, profile, (home), list, notifications with dot badge.
7. **Coupon coin**: gold radial-gradient coin with a star, used for all coupon values.
8. Buttons: primary (gold fill, dark teal text), secondary (glass outline), destructive (red gradient). Inputs: glass fill, 1 px border, gold focus ring. Dialogs: deep teal with rounded 20.
9. Empty, loading (skeleton shimmer) and error states with friendly illustrations.

## Screens to design
**A. Entry** — Splash with logo + star; Login; Register (name, class, gender, family) with step indicator.
**B. Home** — dark gradient header (avatar, greeting, role chip) over a rounded light-teal sheet titled «أنشطة الكنيسة» with stacked activity cards: مدارس الأحد (gold flagship), مدرسة الألحان, الكتاب المقدس, **نجم الميلاد (festive red, seasonal)**, القداس (coming soon).
**C. Side drawer** (right, 75 % width) — glass header with avatar and green "نشط الآن" status, glass menu rows: مسابقات, المنهج الأسبوعي, أعياد الميلاد, لوحة التحكم, الإعدادات, المساعدة, switch account (blue), logout (red), footer with version.
**D. Profile** — big coupon balance card with the gold coin, editable avatar with customizer entry, info tiles (class, family, phone), «الأوسمة» badge row (e.g. نجم الميلاد star badge with glow), change password.
**E. Store** — coupon balance on top, product grid cards with price in coins, purchase confirmation dialog.
**F. Sunday school / weekly curriculum** — lessons list by week, lesson detail with video/reading/quiz tabs.
**G. Hymns school** — hymn list with progress ticks, hymn detail with lyrics (RTL, large readable type) and audio player bar.
**H. Bible** — books grid (Old / New Testament tabs), chapter picker bottom sheet, reader on warm off-white page, search with highlighted results, daily quiz banner.
**I. «نجم الميلاد» seasonal section (hero feature — give it extra polish)**
  1. *Child home*: a vertical **journey path** ending at a glowing Christmas star: cave → 3 stations → star (stations light up at 25/50/75 %, star glows at 100 %), current stars "50 / 100", coupon line «كوبونات هتاخدها في آخر الموسم: 7», glass segmented tabs «الألحان / مسابقة الأسبوع / حضوري» with done/not-done rows.
  2. *Weekly quiz — timed*: intro card (questions, duration, first-solver bonus), live **MM:SS countdown bar** (turns red under 10 s), question card with large radio options, submit; result screen with score, stars, coupons, and a celebratory **«أنت الأول! 🌟»** banner variant.
  3. *Attendance*: Koiak night vigils list with ticks; Eid liturgy row appears only when enabled.
  4. *Servant marking*: tabs الألحان / الحضور, item selector chips, child checklist with checkboxes and "family data incomplete" warning.
  5. *Admin*: season card (title, target stars, active switch, max attainable stars + 80 % suggestion), Eid toggle, items lists with add buttons, weekly quizzes, quiz editor, and a destructive-styled «صرف كوبونات الموسم» with a confirmation dialog.
  6. *Badge unlock*: celebratory modal with confetti and the star badge.
**J. Admin/Servant tools** — manage classes, attendance, notifications list, support/help, settings (theme, language, notifications).
**K. Notifications & chat** — notification list with type icons; simple chat list and thread.

## Design principles
- Child-friendly, never childish: generous spacing (8-pt grid, 20 px screen gutters), large rounded shapes, clear hierarchy, one primary action per screen.
- Gold = emphasis only (one gold element per screen where possible).
- Motion hints to annotate: stars filling along the path, countdown pulse, badge pop with spring, card press scale 0.98.
- Accessibility: never rely on color alone (use icons/labels for done/not-done), support large text.
- Consistency: identical headers, spacing and component states across all screens; show default, pressed, disabled and error states for key components.

## Deliverables
1. A design-system overview frame (colors, type scale, spacing, radii, shadows, glass recipe, icons, all components with states).
2. All screens above in Arabic RTL, light-sheet and dark-glass variants as described, mobile 390×844.
3. A prototype flow: Login → Home → نجم الميلاد → Quiz → Result → Profile badge.
4. Keep names, numbers and sample data realistic and in Arabic.
