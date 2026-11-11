/// The 32 letters of the Coptic (Bohairic) alphabet, for the Hymns School
/// "learn the letters" lesson.
///
/// Coptic text is written in the keyboard encoding of the bundled
/// `Athanasius` font (the same font the hymns use), so it renders as Coptic
/// only with `fontFamily: 'Athanasius'`. The matching Unicode letter is kept
/// alongside for accessibility / future use.
///
/// Sounds follow the pronunciation used in church today.
library;

enum CopticLetterOrigin { greek, demotic }

class CopticLetter {
  /// Stable id, also the audio file name: `assets/coptic/audio/<id>.mp3`
  /// (letter sound) and `assets/coptic/audio/<id>_word.mp3` (example word).
  final String id;

  /// Athanasius-font keys for the capital and small letter.
  final String upper;
  final String lower;

  /// Unicode Coptic small letter.
  final String unicode;

  final String nameAr;
  final String nameEn;

  /// How the letter sounds, in Arabic.
  final String sound;

  /// Extra pronunciation rules, if any.
  final String? soundNote;

  /// Example word (Athanasius keys), its Arabic pronunciation and meaning.
  /// Null for ⲋ (sou), which is only used as the numeral 6.
  final String? word;
  final String? wordSound;
  final String? wordMeaning;

  final CopticLetterOrigin origin;

  const CopticLetter({
    required this.id,
    required this.upper,
    required this.lower,
    required this.unicode,
    required this.nameAr,
    required this.nameEn,
    required this.sound,
    this.soundNote,
    this.word,
    this.wordSound,
    this.wordMeaning,
    this.origin = CopticLetterOrigin.greek,
  });

  String get letterAudioAsset => 'coptic/audio/$id.mp3';
  String get wordAudioAsset => 'coptic/audio/${id}_word.mp3';
}

const List<CopticLetter> copticAlphabet = [
  CopticLetter(
    id: 'alpha', upper: 'A', lower: 'a', unicode: 'ⲁ',
    nameAr: 'ألفا', nameEn: 'Alpha',
    sound: 'أ (فتحة)',
    word: 'agaph', wordSound: 'أغابي', wordMeaning: 'محبة',
  ),
  CopticLetter(
    id: 'vida', upper: 'B', lower: 'b', unicode: 'ⲃ',
    nameAr: 'ڤيدا', nameEn: 'Vida',
    sound: 'ڤ',
    soundNote: 'وتُنطق «ب» في بعض الأسماء العبرية.',
    word: 'bacileuc', wordSound: 'ڤاسيليفس', wordMeaning: 'ملك',
  ),
  CopticLetter(
    id: 'gamma', upper: 'G', lower: 'g', unicode: 'ⲅ',
    nameAr: 'غمّا', nameEn: 'Gamma',
    sound: 'غ',
    soundNote: 'وتُنطق «ج» قبل إي ويوطا وإيتا وإبسيلون، '
        'وتُنطق «ن» قبل غمّا وكابا وإكسي وكي.',
    word: 'gabrihl', wordSound: 'غبريال', wordMeaning: 'الملاك غبريال',
  ),
  CopticLetter(
    id: 'delta', upper: 'D', lower: 'd', unicode: 'ⲇ',
    nameAr: 'دلتا', nameEn: 'Delta',
    sound: 'د',
    soundNote: 'وتُنطق «ذ» في الكلمات اليونانية.',
    word: 'dauid', wordSound: 'داڤيد', wordMeaning: 'داود النبي',
  ),
  CopticLetter(
    id: 'ei', upper: 'E', lower: 'e', unicode: 'ⲉ',
    nameAr: 'إي', nameEn: 'Ei',
    sound: 'إ (كسرة قصيرة)',
    word: 'ekklhcia', wordSound: 'إكليسيا', wordMeaning: 'الكنيسة',
  ),
  CopticLetter(
    id: 'sou', upper: '<', lower: ',', unicode: 'ⲋ',
    nameAr: 'سو', nameEn: 'Sou',
    sound: 'لا يُنطق',
    soundNote: 'يُستخدم فقط ليدل على الرقم ٦.',
  ),
  CopticLetter(
    id: 'zita', upper: 'Z', lower: 'z', unicode: 'ⲍ',
    nameAr: 'زيتا', nameEn: 'Zita',
    sound: 'ز',
    word: 'zwh', wordSound: 'زوي', wordMeaning: 'حياة',
  ),
  CopticLetter(
    id: 'ita', upper: 'H', lower: 'h', unicode: 'ⲏ',
    nameAr: 'إيتا', nameEn: 'Ita',
    sound: 'ي (ياء ممدودة)',
    word: 'hliac', wordSound: 'إيلياس', wordMeaning: 'إيليا النبي',
  ),
  CopticLetter(
    id: 'thita', upper: 'Q', lower: 'q', unicode: 'ⲑ',
    nameAr: 'ثيتا', nameEn: 'Thita',
    sound: 'ث',
    soundNote: 'وتُنطق «ت» في بعض الكلمات.',
    word: 'qeotokoc', wordSound: 'ثيئوطوكوس', wordMeaning: 'والدة الإله',
  ),
  CopticLetter(
    id: 'yota', upper: 'I', lower: 'i', unicode: 'ⲓ',
    nameAr: 'يوطا', nameEn: 'Yota',
    sound: 'ي / إ',
    word: 'ihcouc', wordSound: 'إيسوس', wordMeaning: 'يسوع',
  ),
  CopticLetter(
    id: 'kappa', upper: 'K', lower: 'k', unicode: 'ⲕ',
    nameAr: 'كابا', nameEn: 'Kappa',
    sound: 'ك',
    word: 'kurie', wordSound: 'كيريّه', wordMeaning: 'يا رب',
  ),
  CopticLetter(
    id: 'lavla', upper: 'L', lower: 'l', unicode: 'ⲗ',
    nameAr: 'لولا', nameEn: 'Lavla',
    sound: 'ل',
    word: 'laoc', wordSound: 'لاؤس', wordMeaning: 'شعب',
  ),
  CopticLetter(
    id: 'mi', upper: 'M', lower: 'm', unicode: 'ⲙ',
    nameAr: 'مي', nameEn: 'Mi',
    sound: 'م',
    word: 'maria', wordSound: 'ماريا', wordMeaning: 'مريم',
  ),
  CopticLetter(
    id: 'ni', upper: 'N', lower: 'n', unicode: 'ⲛ',
    nameAr: 'ني', nameEn: 'Ni',
    sound: 'ن',
    word: 'nou;', wordSound: 'نوتي', wordMeaning: 'إله',
  ),
  CopticLetter(
    id: 'exi', upper: '{', lower: '[', unicode: 'ⲝ',
    nameAr: 'إكسي', nameEn: 'Exi',
    sound: 'كس',
    word: 'do[a', wordSound: 'ذوكسا', wordMeaning: 'مجد',
  ),
  CopticLetter(
    id: 'o', upper: 'O', lower: 'o', unicode: 'ⲟ',
    nameAr: 'أو', nameEn: 'O',
    sound: 'أو (قصيرة)',
    word: 'ouro', wordSound: 'أورو', wordMeaning: 'ملك',
  ),
  CopticLetter(
    id: 'pi', upper: 'P', lower: 'p', unicode: 'ⲡ',
    nameAr: 'بي', nameEn: 'Pi',
    sound: 'ب',
    word: 'parqenoc', wordSound: 'بارثينوس', wordMeaning: 'عذراء',
  ),
  CopticLetter(
    id: 'ro', upper: 'R', lower: 'r', unicode: 'ⲣ',
    nameAr: 'رو', nameEn: 'Ro',
    sound: 'ر',
    word: 'rwmi', wordSound: 'رومي', wordMeaning: 'إنسان',
  ),
  CopticLetter(
    id: 'sima', upper: 'C', lower: 'c', unicode: 'ⲥ',
    nameAr: 'سيما', nameEn: 'Sima',
    sound: 'س',
    word: 'ctauroc', wordSound: 'سطاڤروس', wordMeaning: 'صليب',
  ),
  CopticLetter(
    id: 'tav', upper: 'T', lower: 't', unicode: 'ⲧ',
    nameAr: 'طاڤ', nameEn: 'Tav',
    sound: 'ت / ط',
    soundNote: 'وتُنطق «د» بعد حرف ني.',
    word: 'taio', wordSound: 'طايو', wordMeaning: 'كرامة',
  ),
  CopticLetter(
    id: 'epsilon', upper: 'U', lower: 'u', unicode: 'ⲩ',
    nameAr: 'إبسيلون', nameEn: 'Epsilon',
    sound: 'ي',
    soundNote: 'وتُنطق «ڤ» بعد ألفا أو إي، و«و» مع أو.',
    word: 'umnoc', wordSound: 'إيمنوس', wordMeaning: 'تسبحة',
  ),
  CopticLetter(
    id: 'fi', upper: 'V', lower: 'v', unicode: 'ⲫ',
    nameAr: 'في', nameEn: 'Fi',
    sound: 'ف',
    word: 'vnou;', wordSound: 'إفنوتي', wordMeaning: 'الله',
  ),
  CopticLetter(
    id: 'khi', upper: 'X', lower: 'x', unicode: 'ⲭ',
    nameAr: 'كي', nameEn: 'Khi',
    sound: 'ك / خ',
    soundNote: 'وتُنطق «ش» قبل إي ويوطا وإيتا.',
    word: 'xere', wordSound: 'شيري', wordMeaning: 'السلام لكِ',
  ),
  CopticLetter(
    id: 'epsi', upper: 'Y', lower: 'y', unicode: 'ⲯ',
    nameAr: 'إبسي', nameEn: 'Epsi',
    sound: 'بس',
    word: 'yuxh', wordSound: 'إبسيشي', wordMeaning: 'نفس',
  ),
  CopticLetter(
    id: 'omega', upper: 'W', lower: 'w', unicode: 'ⲱ',
    nameAr: 'أوميجا', nameEn: 'Omega',
    sound: 'أو (ممدودة)',
    word: 'wcanna', wordSound: 'أوصنّا', wordMeaning: 'خلّصنا',
  ),
  // Letters taken from Demotic (Egyptian), not found in Greek.
  CopticLetter(
    id: 'shai', upper: '}', lower: ']', unicode: 'ϣ',
    nameAr: 'شاي', nameEn: 'Shai',
    sound: 'ش',
    word: ']lhl', wordSound: 'إشليل', wordMeaning: 'يصلّي',
    origin: CopticLetterOrigin.demotic,
  ),
  CopticLetter(
    id: 'fai', upper: 'F', lower: 'f', unicode: 'ϥ',
    nameAr: 'فاي', nameEn: 'Fai',
    sound: 'ف',
    word: 'ftoou', wordSound: 'إفطوؤو', wordMeaning: 'أربعة',
    origin: CopticLetterOrigin.demotic,
  ),
  CopticLetter(
    id: 'khai', upper: '"', lower: "'", unicode: 'ϧ',
    nameAr: 'خاي', nameEn: 'Khai',
    sound: 'خ',
    word: "'en", wordSound: 'خين', wordMeaning: 'في',
    origin: CopticLetterOrigin.demotic,
  ),
  CopticLetter(
    id: 'hori', upper: '|', lower: r'\', unicode: 'ϩ',
    nameAr: 'هوري', nameEn: 'Hori',
    sound: 'هـ',
    word: r'\irhnh', wordSound: 'هيريني', wordMeaning: 'سلام',
    origin: CopticLetterOrigin.demotic,
  ),
  CopticLetter(
    id: 'janja', upper: 'J', lower: 'j', unicode: 'ϫ',
    nameAr: 'جنجا', nameEn: 'Janja',
    sound: 'ج',
    word: 'jom', wordSound: 'جوم', wordMeaning: 'قوة',
    origin: CopticLetterOrigin.demotic,
  ),
  CopticLetter(
    id: 'tshima', upper: 'S', lower: 's', unicode: 'ϭ',
    nameAr: 'تشيما', nameEn: 'Tshima',
    sound: 'تش',
    word: 'soic', wordSound: 'تشويس', wordMeaning: 'رب / سيد',
    origin: CopticLetterOrigin.demotic,
  ),
  CopticLetter(
    id: 'ti', upper: ':', lower: ';', unicode: 'ϯ',
    nameAr: 'تي', nameEn: 'Ti',
    sound: 'تي',
    word: ';mi', wordSound: 'تيمي', wordMeaning: 'قرية',
    origin: CopticLetterOrigin.demotic,
  ),
];
