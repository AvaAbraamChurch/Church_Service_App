# Stitch — one prompt per screen (English)

**How to use:** Paste the "Shared preamble" before every screen prompt (or set it once as the project context in Stitch), then ask for each screen. All screens: mobile 390×844, Arabic UI copy, full RTL. Arabic strings are given in quotes with their meaning in parentheses; keep the Arabic on screen.

---

## Shared preamble (paste with every screen)

Design one mobile screen (390×844) for a Coptic Orthodox church kids' app (ages 6–15, plus servants and priests). UI language Arabic, full RTL (back arrows point right, chevrons point left, progress fills right→left). Font Alexandria (weights 400/600/700). Tokens: ground deep teal #003844; surface #004D56; brand teal #009CA6; soft sheet #7ECFD0; near-white #E6FAF6; single accent gold #D3A34E (dark gold #B97C3A); success #6FCF97; danger/festive red #E63946. Text on dark: white / 70 % white / 50 % white; on light: #003844. Large backgrounds use the gradient #003844 → #00727A → #009CA6 (top-right to bottom-left) with a faint 40 %-opacity pattern. Glass tiles: white 10 %→5 % gradient fill, 1 px white 10–20 % border, background blur 14, radius 16. Icon squares 50×50, radius 12, two-color gradient with tinted shadow. Cards radius 20, buttons radius 12, top sheets radius 28, soft glow shadows tinted with the element's own color. 8-pt grid, 20 px gutters, touch targets ≥ 48 px, WCAG AA contrast. Gold is for emphasis only (about one gold element per screen). Rounded outline icons. Friendly for children but clean and professional. Use realistic Arabic sample content.

---

## 1) Splash
Centered logo (cross plus a small star) inside a gold ring. App name "برنامج أبناء الملك" (Sons of the King program) in white, 28 bold. Tagline in 70 % white. Gradient background with the faint pattern. Three small loading dots near the bottom.

## 2) Login
Gradient background with a friendly star illustration above a glass card. Fields: username/email and password (show/hide eye). Primary gold button "دخول" (Log in). Text link "نسيت كلمة المرور؟" (Forgot password?). Divider "أو" (or). Secondary glass button "إنشاء حساب جديد" (Create account). Also show an inline error state under the password field.

## 3) Register (stepper)
Top step indicator with 3 steps: "البيانات" (details) – "الخدمة" (service) – "التأكيد" (confirm). Show step 2: glass inputs for full name, class (dropdown), gender (segmented control male/female), family (dropdown). Sticky bottom bar with "السابق" (Back, glass) and "التالي" (Next, gold). Include a field validation hint.

## 4) Home
Dark gradient header: service name in gold on the right ("خدمة ابتدائي - بنين"), menu icon and avatar with a gold ring on the left, "مرحبا بك" (Welcome) in 70 % white, user name 28 bold, outlined gold role chip. Below, a rounded light-teal sheet (#7ECFD0, top radius 28) with a section header "أنشطة الكنيسة" (Church activities) with a fading gold rule and ✛. Stacked activity cards: "مدارس الأحد" (Sunday school, gold flagship), "مدرسة الألحان" (Hymns school), "الكتاب المقدس" (Bible), "نجم الميلاد" (Christmas Star, festive red, seasonal), "القداس" (Liturgy, muted with a "قريباً" / Coming soon pill). Each card: 60 px icon medallion (white 18 % fill, white 30 % ring), title 22 bold, small clock icon + schedule subtitle, left chevron. Bottom nav: mint bar with a raised circular teal home button in the center notch; icons for chat, profile, list, and notifications with a red dot.

## 5) Side drawer
Right-side drawer at 75 % width over a dimmed home screen. Gradient background with the pattern. Glass header: 72 px avatar with white ring, "مرحباً بك" + user name, green pill "نشط الآن" (Active now). Glass menu rows with gradient icon squares: "مسابقات" (Quizzes, green), "المنهج الأسبوعي" (Weekly curriculum, teal), "اعياد الميلاد" (Birthdays, coral), "لوحة التحكم" (Control panel, purple), "الإعدادات" (Settings, amber), "المساعدة" (Help, blue). Then a blue gradient "تبديل الحساب" (Switch account) button and a red gradient "تسجيل الخروج" (Log out) button. Footer: app name and version.

## 6) Profile
Gradient header with a large editable avatar (camera badge) and the name. Big coupon card: gold coin with a star, balance "1,250 كوبون", button "المتجر" (Store). A "الأوسمة" (Badges) row: the Christmas Star badge with a soft glow, locked badges dimmed. Glass info tiles: class, family, phone, birth date. Buttons: "تخصيص الصورة الرمزية" (Customize avatar), "تغيير كلمة المرور" (Change password), destructive "تسجيل الخروج".

## 7) Avatar customizer
Live avatar preview at the top in a gold ring. Glass category tabs: face, hair, clothes, accessories. Grid of option thumbnails with a gold outline on the selected one; locked items show a lock and a coin price. Bottom bar: "حفظ" (Save, gold) and "إعادة تعيين" (Reset, glass).

## 8) Store
Header with a balance pill (coin + number). Category chips. Two-column grid of product cards: image, name, price with coin, "اشتري" (Buy) button; include one disabled "غير كافٍ" (Not enough) state. Also a purchase confirmation dialog (deep teal, radius 20): product, price, balance after purchase, buttons "تأكيد الشراء" (Confirm) and "إلغاء" (Cancel).

## 9) Weekly curriculum (child)
Horizontal week selector chips. Lesson cards with cover, title, status pill ("جديد" new / "تم" done) and a progress ring. Top glass summary card: "أسبوع 5 من 12" (Week 5 of 12) with a progress bar.

## 10) Lesson detail
Cover image header, lesson title, servant name. Glass segmented tabs: "القراءة" (Reading) / "الفيديو" (Video) / "اختبار" (Quiz). Reading tab: large readable RTL text with a verse callout card that has a gold side rule. Sticky bottom gold button "ابدأ الاختبار" (Start quiz).

## 11) Hymns school
Progress header "حفظت 8 من 24 لحن" (Memorized 8 of 24 hymns). Rows: gradient icon, hymn name, small Coptic title, done tick or empty circle, play button. Filter chips by season.

## 12) Hymn detail
Hymn title; large lyrics block (Arabic transliteration with a translation toggle) and the current line highlighted. Bottom audio player: play/pause, seek bar, speed chip, repeat.

## 13) Bible — home
Glass search bar on top. "أكمل القراءة" (Continue reading) card with the last chapter. Banners for a live reading session and the Bible quiz. Glass tabs "العهد القديم / العهد الجديد" (Old / New Testament). Books grid of chips with book names.

## 14) Bible — reader
Warm off-white page #FBFAF5 with ink #1F2A2E and a teal app bar. Large Arabic text with small gold verse numbers, a selected-verse highlight, a bottom sheet with actions (highlight, copy, share), and a font-size control.

## 15) Bible — search
Search field, result count, result cards with the book/chapter reference in gold and the matched word highlighted.

## 16) Christmas Star — child home (most important screen)
Gradient background. A glass card with the **journey path**: a vertical path from bottom to top — cave → 3 stations → a glowing Christmas star. Reached nodes are green, the current station has a thick ring, the star glows gold at 100 %. Text "نجومك: 50 / 100" (Your stars) and star counts per station. Below it a gold line "كوبونات هتاخدها في آخر الموسم: 7" (Coupons you'll receive at season end) with the coin. Glass segmented tabs "الألحان / مسابقة الأسبوع / حضوري" (Hymns / Weekly quiz / My attendance). A glass list: rows with a green ✔ done or empty ○ not-done state, title, and "4 نجمة · 2 كوبون".

## 17) Christmas Star — weekly quiz intro
Glass card: timer icon, title "مسابقة الأسبوع الأول", "5 أسئلة — عندك 60 ثانية" (5 questions — you have 60 seconds), line "أول واحد يحل صح بياخد بونص 20% 🌟" (first correct solver gets a 20 % bonus), amber warning "الوقت بيتحسب بمجرد ما تدوس ابدأ" (the clock starts when you tap Start), large gold "ابدأ" (Start) button.

## 18) Christmas Star — quiz in progress
Top bar with a large live countdown "01:05" (turns red under 10 s with a gentle pulse). Question card "١. مين اللي ولد في بيت لحم؟" (Who was born in Bethlehem?) with 3–4 large radio options (selected = gold ring and fill). Progress dots. Sticky gold "إرسال الإجابات" (Submit answers) button.

## 19) Christmas Star — result
Celebration with confetti. Variant A: glowing banner "أنت الأول! 🌟" (You're first!) in a gold-outlined glass card. Huge score "5 من 5", "12 نجمة ⭐ · 6 كوبون 🎟️", optional line "وصلت لنجم الميلاد! 🎉" (You reached the Christmas Star!). Answer review list (✔ / ✘ with the correct answer). "رجوع" (Back) button.

## 20) Christmas Star — attendance (child)
Glass list of Koiak night vigils "سهرة كيهك ١…٤" with attended ticks and dates. A gold-bordered row "قداس العيد" (Eid liturgy) that only appears when enabled. Summary chip "حضرت 3 من 4" (Attended 3 of 4).

## 21) Christmas Star — servant marking
Glass tabs "الألحان / الحضور" (Hymns / Attendance). Horizontal chips to pick the hymn. Child checklist: avatar, name, checkbox. One row shows an amber warning "بيانات الأسرة ناقصة" (Family data incomplete) with a disabled checkbox. Top counter "سجّلت 12 من 18" (Marked 12 of 18).

## 22) Christmas Star — admin dashboard
Stack of glass cards: (1) Season: title, "النجوم المطلوبة 100", "أقصى نجوم ممكنة 140", suggested-80 % chip, active switch; (2) Eid liturgy attendance toggle with helper text; (3) Hymns list + "إضافة لحن" (Add hymn); (4) Koiak vigils and Eid liturgy list + add buttons; (5) Weekly quizzes list + "إضافة مسابقة" (Add quiz); (6) "صرف كوبونات الموسم" (Pay out season coupons) with a red gradient button.

## 23) Christmas Star — payout confirmation dialog
Deep-teal dialog, radius 20: title "صرف كوبونات الموسم؟", explanation that every child will receive the coupons they collected. Also design the in-progress variant ("جاري الصرف 12/48"), the result variant (success/failed counts), and buttons "صرف" (gold) / "إلغاء".

## 24) Christmas Star — quiz editor
Glass form: title, week, target classes (multi-select chips), opens/closes (date pickers), duration in seconds, base stars, coupons, first-solver bonus %. Question cards (single choice / true-false) with options and a correct-answer radio, "إضافة سؤال" (Add question), sticky "حفظ المسابقة" (Save quiz).

## 25) Badge unlocked
Full-screen modal over the blurred home. Large gold star badge with a radial glow and rays, confetti, title "مبروك! وصلت لنجم الميلاد 🌟" (Congratulations! You reached the Christmas Star), subtitle, buttons "شوف الوسام في بروفايلك" (See the badge in your profile, gold) and "تمام" (OK, glass).

## 26) Notifications
Header with "تحديد الكل كمقروء" (Mark all read). Grouped list (Today / Yesterday) of glass rows: type icon in a gradient square, title, short text, time, unread gold dot. Include an empty state with an illustration.

## 27) Chat
Conversation list (avatar, name, last message, time, unread badge) and a thread screen with RTL message bubbles (mine = brand teal, theirs = glass), and an input bar with a send button.

## 28) Control panel (priest / admin)
Grid of glass tiles with gradient icon squares: classes, families, attendance, notifications, quizzes, store, Christmas Star, reports. Top stats row: number of children, weekly attendance, season coupons.

## 29) Manage classes
Class cards (name, children count, servant avatars), a floating gold "+" button, and a class detail view with a children list and search.

## 30) Settings & help
Settings list of glass rows with switches (notifications, dark mode), language, about. Help screen: FAQ accordion, "تواصل معنا" (Contact us) form, and quick contact buttons.

---

## Tip
Start with screens **4 (Home)** and **16 (Christmas Star)**. Once you like the look, use Stitch's variations / "apply style" on the rest so everything stays consistent.
