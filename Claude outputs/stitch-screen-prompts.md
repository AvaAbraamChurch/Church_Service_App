# Stitch — prompt لكل شاشة

**الاستخدام:** الصق «البداية المشتركة» قبل كل prompt شاشة (أو خلّيها في أول المشروع في Stitch ثم اطلب كل شاشة بعدها). كل الشاشات: موبايل 390×844، عربي، RTL.

---

## البداية المشتركة (الصقها مع كل شاشة)

Design one mobile screen (390×844) for a Coptic Orthodox church kids' app, Arabic, full RTL, font Alexandria. Style tokens: ground deep teal #003844, surface #004D56, brand teal #009CA6, soft sheet #7ECFD0, near-white #E6FAF6, single accent gold #D3A34E (dark gold #B97C3A), success #6FCF97, danger/festive red #E63946. Text on dark white / 70 % white; on light #003844. Big backgrounds use the gradient #003844 → #00727A → #009CA6 (top-right to bottom-left) with a faint 40 % opacity pattern. Glass tiles: white 10 %→5 % gradient, 1 px white 10–20 % border, blur 14, radius 16; icon squares 50×50 radius 12 with a two-color gradient and tinted shadow. Cards radius 20, buttons radius 12, top sheet radius 28, soft tinted glow shadows, 8-pt grid, 20 px gutters, touch targets ≥ 48. Gold is emphasis only (one gold element per screen). Rounded outline icons. Child-friendly but clean and professional. Realistic Arabic sample content.

---

## 1) Splash
Centered logo (cross + Christmas-neutral star) in a gold ring, app name «برنامج أبناء الملك» in white 28 bold, tagline in 70 % white, subtle gradient background with pattern, small loading dots at the bottom.

## 2) تسجيل الدخول
Gradient background. Glass card with fields: البريد/اسم المستخدم, كلمة المرور (show/hide eye). Primary gold button «دخول», text link «نسيت كلمة المرور؟», divider «أو», secondary glass button «إنشاء حساب جديد». Friendly illustration of a star above the card. Inline error state under the password field.

## 3) إنشاء حساب (خطوات)
Step indicator (3 steps: البيانات – الخدمة – التأكيد) at top. Step 2 shown: glass inputs for الاسم الكامل, الفصل (dropdown), النوع (segmented ذكر/أنثى), الأسرة (dropdown). Sticky bottom bar with «السابق» (glass) and «التالي» (gold). Validation hint under a field.

## 4) الرئيسية
Dark gradient header: service name in gold at right («خدمة ابتدائي - بنين»), menu icon and avatar with gold ring at left, «مرحبا بك» 70 % white, user name 28 bold, outlined gold role chip. Below, a rounded light-teal sheet (#7ECFD0, top radius 28) with section header «أنشطة الكنيسة» (gold ✛ rule) and stacked activity cards: مدارس الأحد (gold flagship), مدرسة الألحان, الكتاب المقدس, نجم الميلاد (festive red), القداس (muted + «قريباً» pill). Each card: 60 px icon medallion, title 22 bold, clock subtitle, left chevron. Bottom nav: mint bar with raised circular teal home button in a notch; icons chat, profile, list, notifications with red dot.

## 5) القائمة الجانبية (Drawer)
Right-side drawer 75 % width over a dimmed home. Gradient background with pattern. Glass header: avatar 72 px with white ring, «مرحباً بك» + name, green pill «نشط الآن». Glass rows with gradient icon squares: مسابقات (green), المنهج الأسبوعي (teal), أعياد الميلاد (coral), لوحة التحكم (purple), الإعدادات (amber), المساعدة (blue), then «تبديل الحساب» (blue gradient button) and «تسجيل الخروج» (red gradient). Footer: app name + version.

## 6) البروفايل
Gradient header with large editable avatar (camera badge) and name. Big coupon card: gold coin with star, balance «1,250 كوبون», button «المتجر». «الأوسمة» row of badges (نجم الميلاد star badge with soft glow, locked badges dimmed). Glass info tiles: الفصل، الأسرة، الهاتف، تاريخ الميلاد. Buttons: «تخصيص الصورة الرمزية», «تغيير كلمة المرور», danger «تسجيل الخروج».

## 7) تخصيص الصورة الرمزية
Live avatar preview on top in a gold ring; category tabs (glass): الوجه، الشعر، الملابس، الإكسسوار; grid of option thumbnails with selected gold outline; locked items with lock + coin price; bottom bar «حفظ» gold and «إعادة تعيين» glass.

## 8) المتجر
Header with balance pill (coin + number). Category chips. 2-column grid of product cards: image, name, price with coin, «اشتري» button; one «غير كافٍ» disabled state. Purchase confirmation dialog (deep teal, radius 20): product, price, balance after, «تأكيد الشراء» / «إلغاء».

## 9) المنهج الأسبوعي (للطفل)
Week selector (horizontal chips), lesson cards with cover, title, status pill (جديد / تم), progress ring. Top summary glass card: «أسبوع 5 من 12» with progress bar.

## 10) تفاصيل الدرس
Cover image header, title, servant name. Glass segmented tabs: القراءة / الفيديو / اختبار. Reading tab: large readable RTL text, verse callout card with gold side rule. Sticky bottom «ابدأ الاختبار» gold button.

## 11) مدرسة الألحان
Hymn list with progress header («حفظت 8 من 24 لحن»), rows: gradient icon, hymn name, small Coptic title, done tick / not-done circle, play button. Filter chips by season.

## 12) تفاصيل اللحن
Hymn title, large lyrics block (Arabic transliteration + translation toggle), highlighted current line, bottom audio player: play/pause, seek bar, speed chip, repeat.

## 13) الكتاب المقدس — الرئيسية
Search bar on top (glass), «أكمل القراءة» card with last chapter, banners for live reading session and quiz, glass tabs «العهد القديم / العهد الجديد», books grid (chips with book names).

## 14) الكتاب المقدس — القراءة
Warm off-white page #FBFAF5 with ink #1F2A2E, teal app bar, large Arabic text with small gold verse numbers, selected-verse highlight, bottom sheet with actions (تظليل، نسخ، مشاركة), font-size control.

## 15) الكتاب المقدس — البحث
Search field, result count, result cards with book/chapter reference in gold and the matched word highlighted.

## 16) نجم الميلاد — الرئيسية (للطفل) ★ أهم شاشة
Gradient background. Glass card with the **journey path**: vertical path from bottom to top — cave → 3 stations → glowing Christmas star; reached nodes in green, current station with thick ring, star glowing gold at 100 %; text «نجومك: 50 / 100» and station star counts. Below, gold line «كوبونات هتاخدها في آخر الموسم: 7» with the coin. Glass segmented tabs «الألحان / مسابقة الأسبوع / حضوري». List in a glass plate: rows with done ✔ (green) / not-done ○, title, «4 نجمة · 2 كوبون».

## 17) نجم الميلاد — مسابقة الأسبوع (مقدمة)
Glass card: timer icon, title «مسابقة الأسبوع الأول», «5 أسئلة — عندك 60 ثانية», line «أول واحد يحل صح بياخد بونص 20% 🌟», warning in amber «الوقت بيتحسب بمجرد ما تدوس ابدأ», big gold «ابدأ» button.

## 18) نجم الميلاد — المسابقة (جاري الحل)
Top bar with live countdown «01:05» big (turns red under 10 s with pulse). Question card «١. مين اللي ولد في بيت لحم؟» with 3–4 large radio options (selected = gold ring + filled), question progress dots, sticky «إرسال الإجابات» gold button.

## 19) نجم الميلاد — النتيجة
Celebration with confetti. Variant A: glowing banner «أنت الأول! 🌟» in a gold-outlined glass card. Score «5 من 5» huge, «12 نجمة ⭐ · 6 كوبون 🎟️», optional line «وصلت لنجم الميلاد! 🎉», answer review list (✔ / ✘ with correct answer), «رجوع» button.

## 20) نجم الميلاد — الحضور (للطفل)
Glass plate list of Koiak night vigils «سهرة كيهك ١…٤» with attended ticks and dates; a gold-bordered row «قداس العيد» that appears only when enabled; summary chip «حضرت 3 من 4».

## 21) نجم الميلاد — شاشة الخادم (التسجيل)
Glass tabs «الألحان / الحضور». Item selector (horizontal chips of hymns). Child checklist rows with avatar, name, checkbox; one row with amber warning «بيانات الأسرة ناقصة» and disabled checkbox. Top counter «سجّلت 12 من 18».

## 22) نجم الميلاد — لوحة الإدارة
Stack of glass cards: (1) الموسم: title, «النجوم المطلوبة 100», «أقصى نجوم ممكنة 140», suggested 80 % chip, active switch; (2) حضور قداس العيد toggle with helper text; (3) الألحان list + «إضافة لحن»; (4) سهرات كيهك وقداس العيد + add buttons; (5) مسابقات الأسبوع list + «إضافة مسابقة»; (6) «صرف كوبونات الموسم» with red gradient button.

## 23) نجم الميلاد — صرف الكوبونات (حوار تأكيد)
Dialog deep teal radius 20: title «صرف كوبونات الموسم؟», explanation «هتتضاف لكل طفل الكوبونات اللي جمعها…», progress state variant «جاري الصرف 12/48», result variant with success/failed counts, buttons «صرف» (gold) / «إلغاء».

## 24) نجم الميلاد — محرر المسابقة
Glass form: عنوان، الأسبوع، الفصول المستهدفة (multi-select chips)، فتح/إغلاق (date pickers), المدة بالثواني، نجوم أساسية، كوبونات، نسبة بونص الأول. Question cards (single choice / true-false), options with correct-answer radio, «إضافة سؤال», sticky «حفظ المسابقة».

## 25) وسام نجم الميلاد (فتح وسام)
Full-screen modal over blurred home: big gold star badge with radial glow and rays, confetti, title «مبروك! وصلت لنجم الميلاد 🌟», subtitle, buttons «شوف الوسام في بروفايلك» (gold) and «تمام» (glass).

## 26) الإشعارات
Header with «تحديد الكل كمقروء». Grouped list (اليوم / أمس) of glass rows: type icon in gradient square, title, short text, time, unread gold dot. Empty state with illustration.

## 27) الدردشة
Conversation list (avatar, name, last message, time, unread badge) + thread screen with RTL message bubbles (mine = brand teal, theirs = glass), input bar with send button.

## 28) لوحة التحكم (للكاهن/الأدمن)
Grid of glass tiles with gradient icon squares: الفصول، الأسر، الحضور، الإشعارات، المسابقات، المتجر، نجم الميلاد، التقارير. Top stats row: عدد الأطفال، حضور الأسبوع، كوبونات الموسم.

## 29) إدارة الفصول
Class list cards (name, children count, servants avatars), floating gold «+» button, class detail with children list and search.

## 30) الإعدادات والمساعدة
Settings list of glass rows with switches (إشعارات، الوضع الغامق)، اللغة، حول التطبيق. Help screen: FAQ accordion + «تواصل معنا» form and quick contact buttons.

---

## نصيحة للتشغيل
ابدأ بشاشة **4 (الرئيسية)** و**16 (نجم الميلاد)**، وبعد ما تعجبك استخدم «Generate variations»/«Apply style» على الباقي عشان الشكل يفضل موحد.
