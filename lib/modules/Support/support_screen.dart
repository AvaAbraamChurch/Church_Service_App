import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Home/stitch_widgets.dart';
import '../../core/constants/app_version.dart';

/// Stitch `_29` help tab: quick contact, FAQ, a contact form that opens
/// WhatsApp/e-mail with the message filled in, social links and app info.
class SupportScreen extends StatefulWidget {
  /// Overrides how links are opened (tests).
  final Future<bool> Function(Uri uri)? openUri;

  const SupportScreen({super.key, this.openUri});

  static const phone = '01270464705';
  static const email = 'andrewmichel2002@gmail.com';
  static const facebook = 'https://facebook.com';
  static const instagram = 'https://instagram.com';
  static const youtube = 'https://youtu.be/h7FipiSG_p4';

  /// Egyptian local mobile (01xxxxxxxxx) → international digits for wa.me.
  static String waNumber(String local) {
    final d = local.replaceAll(RegExp(r'\D'), '');
    if (d.startsWith('20')) return d;
    if (d.startsWith('0')) return '2$d';
    return d;
  }

  static const faq = <(IconData, String, String)>[
    (
      Icons.stars_rounded,
      'إزاي أجمع كوبونات؟',
      'بالحضور في مدارس الأحد والقداس، وحفظ وتسميع اللحن والآية لخادم الفصل، والمشاركة في مسابقات الكتاب المقدس ونجم الميلاد. خادم الفصل هو اللي بيضيف الكوبونات.',
    ),
    (
      Icons.redeem_rounded,
      'إزاي أستبدل الكوبونات بهدية؟',
      'افتح «متجر الهدايا»، ضيف الهدية للسلة واطلبها. أمين المتجر بيجهز طلبك وتقدر تتابعه من «تتبع الطلبات» وتستلمه من الكنيسة.',
    ),
    (
      Icons.mic_rounded,
      'إزاي أسمّع لحن؟',
      'افتح اللحن من «الألحان»، اضغط «ابدأ التسميع»، سجّل صوتك وابعته. خادم الفصل هيسمعه ويعتمده أو يكتبلك ملاحظة.',
    ),
    (
      Icons.star_rounded,
      'إيه هو نجم الميلاد؟',
      'مسابقة موسم كيهك: كل لحن تحفظه وكل سهرة تحضرها ومسابقة تحلها بتديك نجوم. لما توصل للهدف بتاخد وسام نجم الميلاد، والكوبونات بتتصرف آخر الموسم.',
    ),
    (
      Icons.lock_reset_rounded,
      'نسيت كلمة السر؟',
      'كلّم خادم الفصل أو أمين الخدمة، يقدر يعمل لك كلمة سر جديدة من لوحة الإدارة.',
    ),
  ];

  static const requestTypes = [
    'استفسار عن الكوبونات والمسابقات',
    'مشكلة في التطبيق أو تسجيل الدخول',
    'استلام هدية من المتجر',
    'اقتراح لتطوير التطبيق',
  ];

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  String _type = SupportScreen.requestTypes.first;
  final _message = TextEditingController();
  final String _version = 'v$kAppVersion';

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _open(Uri uri) async {
    final ok =
        await (widget.openUri ??
            (u) => launchUrl(u, mode: LaunchMode.externalApplication))(uri);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('مش قادر أفتح الرابط على الجهاز ده')),
      );
    }
  }

  Uri _whatsApp([String text = '']) => Uri.parse(
    'https://wa.me/${SupportScreen.waNumber(SupportScreen.phone)}'
    '${text.isEmpty ? '' : '?text=${Uri.encodeComponent(text)}'}',
  );

  Uri _mail(String subject, String body) => Uri(
    scheme: 'mailto',
    path: SupportScreen.email,
    query:
        'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
  );

  String get _composed => '[$_type]\n${_message.text.trim()}';

  void _sendWhatsApp() {
    if (_message.text.trim().isEmpty) return _needText();
    _open(_whatsApp(_composed));
  }

  void _sendEmail() {
    if (_message.text.trim().isEmpty) return _needText();
    _open(_mail(_type, _message.text.trim()));
  }

  void _needText() => ScaffoldMessenger.of(
    context,
  ).showSnackBar(const SnackBar(content: Text('اكتب رسالتك الأول')));

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: StitchScaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xCC00222A),
          foregroundColor: Colors.white,
          title: const Text(
            'المساعدة والدعم',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: ListView(
          key: const Key('support-list'),
          padding: const EdgeInsets.all(16),
          children: [
            _hero(),
            _quickContact(),
            const SizedBox(height: 8),
            const StitchHeading(
              'الأسئلة الشائعة',
              icon: Icons.help_outline_rounded,
            ),
            for (final (i, q) in SupportScreen.faq.indexed) _faqTile(i, q),
            const SizedBox(height: 8),
            _contactForm(),
            _social(),
            _footer(),
          ],
        ),
      ),
    );
  }

  Widget _hero() => StitchCard(
    highlighted: true,
    child: const Row(
      children: [
        Text('🙏', style: TextStyle(fontSize: 40)),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'إحنا هنا عشانك',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'لو عندك سؤال أو مشكلة، شوف الأسئلة الشائعة أو ابعتلنا رسالة.',
                style: TextStyle(color: Stitch.inkMuted, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _quickContact() => Row(
    children: [
      Expanded(
        child: _contactTile(
          key: 'support-whatsapp',
          icon: Icons.chat_rounded,
          label: 'واتساب',
          color: const Color(0xFF25D366),
          onTap: () => _open(_whatsApp()),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _contactTile(
          key: 'support-call',
          icon: Icons.call_rounded,
          label: 'اتصال',
          color: Stitch.aqua,
          onTap: () => _open(Uri(scheme: 'tel', path: SupportScreen.phone)),
          onLongPress: () {
            Clipboard.setData(const ClipboardData(text: SupportScreen.phone));
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('اتنسخ الرقم')));
          },
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _contactTile(
          key: 'support-mail',
          icon: Icons.mail_rounded,
          label: 'إيميل',
          color: Stitch.gold,
          onTap: () => _open(_mail('مساعدة من التطبيق', '')),
        ),
      ),
    ],
  );

  Widget _contactTile({
    required String key,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) => Material(
    color: Stitch.card,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      key: Key(key),
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _faqTile(int i, (IconData, String, String) q) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    decoration: BoxDecoration(
      color: Stitch.card,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: Key('support-faq-$i'),
        leading: Icon(q.$1, color: Stitch.gold),
        iconColor: Stitch.gold,
        collapsedIconColor: Stitch.inkMuted,
        title: Text(
          q.$2,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            q.$3,
            style: const TextStyle(
              color: Stitch.ink,
              fontSize: 13,
              height: 1.7,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _contactForm() => StitchCard(
    key: const Key('support-form'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.mail_outline_rounded, color: Stitch.aqua),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'تواصل مع أمانة الخدمة',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const Key('support-type'),
          initialValue: _type,
          isExpanded: true,
          dropdownColor: const Color(0xFF004D56),
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(labelText: 'نوع الطلب'),
          items: [
            for (final t in SupportScreen.requestTypes)
              DropdownMenuItem(value: t, child: Text(t)),
          ],
          onChanged: (v) => setState(() => _type = v ?? _type),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('support-message'),
          controller: _message,
          maxLines: 4,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: 'تفاصيل الرسالة',
            hintText: 'اكتب سؤالك أو المشكلة اللي قابلتك…',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: StitchButton(
                key: const Key('support-send-whatsapp'),
                label: 'ابعت واتساب',
                icon: Icons.send_rounded,
                onPressed: _sendWhatsApp,
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton(
              key: const Key('support-send-mail'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Stitch.gold,
                side: const BorderSide(color: Stitch.gold),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _sendEmail,
              child: const Text('إيميل'),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _social() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _socialIcon(Icons.facebook_rounded, SupportScreen.facebook, 'facebook'),
        _socialIcon(
          Icons.camera_alt_rounded,
          SupportScreen.instagram,
          'instagram',
        ),
        _socialIcon(
          Icons.smart_display_rounded,
          SupportScreen.youtube,
          'youtube',
        ),
      ],
    ),
  );

  Widget _socialIcon(IconData icon, String url, String name) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: IconButton.filled(
      key: Key('support-$name'),
      style: IconButton.styleFrom(
        backgroundColor: Stitch.card,
        foregroundColor: Colors.white,
        fixedSize: const Size(52, 52),
      ),
      onPressed: () => _open(Uri.parse(url)),
      icon: Icon(icon),
    ),
  );

  Widget _footer() => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 24),
    child: Column(
      children: [
        const Text(
          '«رَبِّي يَسُوعُ يُبَارِكُكُم وَيَحْفَظُ حَيَاتَكُمْ»',
          textAlign: TextAlign.center,
          style: TextStyle(color: Stitch.gold, fontSize: 13),
        ),
        const SizedBox(height: 4),
        Text(
          'نِنشيري إمبورو $_version',
          style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
        ),
      ],
    ),
  );
}
