import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

class AppStrings {
  const AppStrings(this.locale);

  final Locale locale;

  static const supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  static const LocalizationsDelegate<AppStrings> delegate =
      _AppStringsDelegate();

  static AppStrings of(BuildContext context) {
    return Localizations.of<AppStrings>(context, AppStrings)!;
  }

  bool get isArabic => locale.languageCode == 'ar';

  String get appName => _value('WiFi Card', 'واي فاي كارد');
  String get tagline => _value('Router & voucher management', 'إدارة ملفات الراوتر والبطاقات');
  String get dashboard => _value('Overview', 'الرئيسية');
  String get routers => _value('Routers', 'الراوترات');
  String get vouchers => _value('Vouchers', 'البطاقات');
  String get operations => _value('Operations', 'العمليات');
  String get settings => _value('Settings', 'الإعدادات');
  String get system => _value('System', 'النظام');
  String get light => _value('Light', 'فاتح');
  String get dark => _value('Dark', 'داكن');
  String get arabic => _value('Arabic', 'العربية');
  String get english => _value('English', 'الإنجليزية');
  String get appearance => _value('Appearance', 'المظهر');
  String get language => _value('Language', 'اللغة');
  String get accentColor => _value('Accent color', 'اللون الأساسي');
  String get settingsNote => _value(
        'These preferences are currently kept for this running session. Persistent local settings are part of the data foundation section.',
        'تُحفظ هذه التفضيلات أثناء تشغيل التطبيق حالياً. سيُضاف حفظ الإعدادات الدائم ضمن قسم تأسيس البيانات.',
      );
  String get localMode => _value('LOCAL MODE', 'الوضع المحلي');
  String get localModeTitle => _value('Your admin workspace, in one place', 'مساحة الإدارة الخاصة بك في مكان واحد');
  String get localModeDescription => _value(
        'Manage router profiles and issued vouchers locally. External connections remain optional.',
        'أدر ملفات الراوتر والبطاقات الصادرة محلياً. تبقى الاتصالات الخارجية اختيارية.',
      );
  String get statsProfiles => _value('Router profiles', 'ملفات الراوتر');
  String get statsVouchers => _value('Voucher stock', 'مخزون البطاقات');
  String get statsOperations => _value('Operations', 'العمليات');
  String get statsHistory => _value('Activity records', 'سجلات النشاط');
  String get quickActions => _value('Workspace sections', 'أقسام مساحة العمل');
  String get manageRouters => _value('Router profiles', 'ملفات الراوتر');
  String get manageRoutersSubtitle => _value('Connection details and profile settings', 'بيانات الاتصال وإعدادات الملفات');
  String get manageVouchers => _value('Issued vouchers', 'البطاقات الصادرة');
  String get manageVouchersSubtitle => _value('Manual entry and controlled import', 'الإدخال اليدوي والاستيراد المنضبط');
  String get recentActivity => _value('Recent activity', 'النشاط الأخير');
  String get emptyActivity => _value('No activity has been recorded yet.', 'لم يُسجّل أي نشاط حتى الآن.');
  String get dataFoundationNote => _value(
        'The dashboard is ready. Live totals will appear after the local data layer is connected.',
        'لوحة التحكم جاهزة. ستظهر الإحصاءات الفعلية بعد ربط طبقة البيانات المحلية.',
      );
  String get safeScopeTitle => _value('Designed for authorized administration', 'مصمم للإدارة المصرح بها');
  String get safeScopeDescription => _value(
        'The app manages profiles and vouchers that have already been issued. Network validation will use an official admin API or an owner-controlled sandbox only.',
        'يدير التطبيق ملفات الراوتر والبطاقات الصادرة بالفعل. سيقتصر التحقق الشبكي على API إداري رسمي أو بيئة اختبار يملكها المستخدم.',
      );
  String get moduleComing => _value('FOUNDATION IN PROGRESS', 'القسم قيد التأسيس');
  String get routersDescription => _value(
        'Create, edit and organize multiple router profiles. Sensitive credentials will be stored separately from profile metadata.',
        'إنشاء ملفات راوتر متعددة وتعديلها وتنظيمها. ستُفصل بيانات الاعتماد الحساسة عن المعلومات الوصفية للملف.',
      );
  String get vouchersDescription => _value(
        'Keep an inventory of vouchers issued by a source you administer. The inventory will support manual entry, validated import, search and export.',
        'إدارة مخزون البطاقات الصادرة من مصدر تملكه أو تديره. سيدعم القسم الإدخال اليدوي والاستيراد المتحقق منه والبحث والتصدير.',
      );
  String get operationsDescription => _value(
        'Track authorized administrative jobs, progress and outcomes. No password guessing or automated bulk login attempts are part of this app.',
        'متابعة المهام الإدارية المصرح بها وتقدمها ونتائجها. لا يتضمن التطبيق تخمين كلمات المرور أو محاولات تسجيل الدخول الآلية الجماعية.',
      );
  String get sectionNextStep => _value('Next: local data foundation', 'الخطوة التالية: تأسيس البيانات المحلية');
  String get versionLabel => _value('Foundation 0.1.0', 'الإصدار التأسيسي 0.1.0');

  String _value(String englishText, String arabicText) =>
      isArabic ? arabicText : englishText;
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'ar' || locale.languageCode == 'en';

  @override
  Future<AppStrings> load(Locale locale) =>
      SynchronousFuture<AppStrings>(AppStrings(locale));

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}
