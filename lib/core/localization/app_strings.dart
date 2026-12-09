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
  String get drawerBadge => 'HOTSPOT TOOLS';
  String get homeHeaderSubtitle => _value('Main application dashboard', 'الصفحة الرئيسية للتطبيق');
  String get testHeaderSubtitle => _value('Test hotspot cards', 'فحص بطاقات الهوت سبوت');
  String get historyHeaderSubtitle => _value('View previous test results', 'عرض نتائج الفحص السابقة');
  String get settingsHeaderSubtitle => _value('Customize preferences & appearance', 'تخصيص الخيارات والمظهر');
  String get drawerHomeSubtitle => homeHeaderSubtitle;
  String get drawerTestSubtitle => testHeaderSubtitle;
  String get drawerHistorySubtitle => historyHeaderSubtitle;
  String get drawerRoutersSubtitle => _value('Add and manage routers', 'إضافة وإدارة الراوترات');
  String get drawerSettingsSubtitle => settingsHeaderSubtitle;
  String get drawerAboutSubtitle => _value('About this application', 'معلومات حول التطبيق');
  String get drawerExitSubtitle => _value('Close the application', 'إغلاق التطبيق');
  String get dashboard => _value('Home', 'الرئيسية');
  String get testTab => _value('Test', 'الاختبار');
  String get additionalTools => _value('Additional tools', 'أدوات إضافية');
  String get aboutApp => _value('About', 'حول التطبيق');
  String get exitApp => _value('Exit', 'الخروج');
  String get exitConfirmMessage => _value('Do you want to exit WiFi Card?', 'هل تريد الخروج من تطبيق واي فاي كارد؟');
  String get testEngineNotAvailable => _value('The live legacy WebView test engine has not been rebuilt yet. This tab currently provides the authorized verification-session foundation only.', 'لم تتم إعادة بناء محرك الاختبار الحي القديم المعتمد على WebView بعد. تعرض هذه الصفحة حالياً أساس جلسات التحقق المصرح فقط.');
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
  String get settingsSaveFailed => _value(
        'The change is active for this session but could not be saved locally.',
        'تم تطبيق التغيير لهذه الجلسة، لكن تعذر حفظه محلياً.',
      );

  String get settingsLegacyOptionsNotice => _value(
        'These options are read by the legacy WebView engine when a new test operation starts. Changes do not alter a session that is already running.',
        'يقرأ محرك WebView هذه الإعدادات عند بدء عملية اختبار جديدة. ولا تغيّر التعديلات جلسة قيد التشغيل.',
      );

  String get settingsNote => _value(
        'Language, appearance and accent preferences are saved in the local database.',
        'تُحفظ تفضيلات اللغة والمظهر واللون في قاعدة البيانات المحلية.',
      );

  String get backgroundExecutionTitle =>
      _value('Background execution', 'التشغيل في الخلفية');
  String get backgroundExecutionSubtitle => _value(
        'Prepare the phone to keep an active test running with the screen off.',
        'تهيئة الهاتف لمواصلة الاختبار النشط عند إطفاء الشاشة.',
      );
  String get backgroundExecutionDescription => _value(
        'Active WebView tests already use an Android foreground service and CPU/Wi-Fi locks only for the session. These controls help remove manufacturer battery restrictions; Android still makes the final decision.',
        'تستخدم اختبارات WebView النشطة بالفعل خدمة Android أمامية وأقفال المعالج وWi-Fi خلال الجلسة فقط. تساعد هذه الإعدادات على إزالة قيود البطارية لدى الشركة المصنعة، مع بقاء القرار النهائي لنظام Android.',
      );
  String get backgroundExecutionDeviceInfo =>
      _value('Device information', 'معلومات الجهاز');
  String get backgroundExecutionBatteryTitle =>
      _value('Battery restrictions', 'قيود البطارية');
  String get backgroundExecutionOptimizationTitle =>
      _value('Battery optimization', 'تحسين البطارية');
  String get backgroundExecutionOptimizationAllowed => _value(
        'Wi-Fi Card is excluded from battery optimization.',
        'تطبيق Wi-Fi Card مستثنى من تحسين البطارية.',
      );
  String get backgroundExecutionOptimizationRestricted => _value(
        'Battery optimization can restrict background work. Exclude Wi-Fi Card in system settings.',
        'قد يقيّد تحسين البطارية العمل في الخلفية. استثنِ Wi-Fi Card من إعدادات النظام.',
      );
  String get backgroundExecutionOptimizationUnavailable => _value(
        'Battery optimization status is not applicable on this Android version.',
        'حالة تحسين البطارية غير مطبقة على إصدار Android هذا.',
      );
  String get backgroundExecutionPowerSave => _value(
        'System power saving mode',
        'وضع توفير الطاقة في النظام',
      );
  String get backgroundExecutionPowerSaveOn =>
      _value('Power saving mode is enabled.', 'وضع توفير الطاقة مفعّل.');
  String get backgroundExecutionPowerSaveOff =>
      _value('Power saving mode is off.', 'وضع توفير الطاقة متوقف.');
  String get backgroundExecutionOpenOptimization =>
      _value('Open battery optimization settings', 'فتح إعدادات تحسين البطارية');
  String get backgroundExecutionOpenAppSettings =>
      _value('Open app settings', 'فتح إعدادات التطبيق');
  String get backgroundExecutionRefresh => _value('Refresh status', 'تحديث الحالة');
  String get backgroundExecutionVendorTitle =>
      _value('Manufacturer-specific setup', 'إعدادات الشركة المصنعة');
  String get backgroundExecutionHonorInstructions => _value(
        'On HONOR / Huawei: 1) In Settings, search for App launch or Launch, open Wi-Fi Card, turn off Manage automatically, then allow Auto-launch, Secondary launch and Run in background when those switches are shown. 2) Search for Battery optimization, show All apps, choose Wi-Fi Card and set it to Don’t allow. 3) Search for Stay connected when device sleeps and enable it if available. 4) In Recent apps, swipe down on Wi-Fi Card to show the lock icon. Menu names vary by MagicOS version.',
        'على HONOR / Huawei: 1) افتح الإعدادات وابحث عن App launch أو Launch، ثم اختر Wi-Fi Card وأوقف Manage automatically واسمح بخيارات Auto-launch وSecondary launch وRun in background عند ظهورها. 2) ابحث عن Battery optimization، واعرض All apps، واختر Wi-Fi Card ثم Don’t allow. 3) ابحث عن Stay connected when device sleeps وفعّله إن كان متاحاً. 4) افتح التطبيقات الأخيرة واسحب بطاقة Wi-Fi Card إلى الأسفل حتى تظهر علامة القفل. قد تختلف أسماء القوائم حسب إصدار MagicOS.',
      );
  String get backgroundExecutionGenericInstructions => _value(
        'On other Android brands: open Wi-Fi Card in App info, set Battery usage or Background activity to Unrestricted / Allow background activity when available, permit background data, and keep Wi-Fi connected during sleep. Exact labels depend on the manufacturer and Android version.',
        'على بقية أجهزة Android: افتح معلومات تطبيق Wi-Fi Card، واجعل استخدام البطارية أو نشاط الخلفية Unrestricted أو Allow background activity عند توفره، واسمح ببيانات الخلفية، وحافظ على اتصال Wi-Fi أثناء السكون. تختلف أسماء الخيارات حسب الشركة وإصدار Android.',
      );
  String get backgroundExecutionRuntimeTitle =>
      _value('Live session diagnostics', 'تشخيص الجلسة الحالية');
  String get backgroundExecutionRuntimeIdle => _value(
        'No active test session. CPU and Wi-Fi locks are intentionally released when a session is not running.',
        'لا توجد جلسة اختبار نشطة. تُحرر أقفال المعالج وWi-Fi عمداً عند عدم تشغيل جلسة.',
      );
  String get backgroundExecutionRuntimeActive => _value(
        'A WebView test session is active. Refresh this page to re-check the native service and its locks.',
        'توجد جلسة اختبار WebView نشطة. حدّث هذه الصفحة لإعادة فحص خدمة Android وأقفالها.',
      );
  String get backgroundExecutionServiceState =>
      _value('Foreground service state', 'حالة الخدمة الأمامية');
  String get backgroundExecutionServiceActive =>
      _value('Foreground service is running', 'خدمة الاختبار تعمل');
  String get backgroundExecutionServiceInactive =>
      _value('Foreground service is not active', 'خدمة الاختبار غير نشطة');
  String get backgroundExecutionCpuLockTitle =>
      _value('CPU wake lock', 'قفل إبقاء المعالج مستيقظاً');
  String get backgroundExecutionCpuLockHeld => _value('Held', 'مفعّل');
  String get backgroundExecutionCpuLockMissing => _value('Not held', 'غير مفعّل');
  String get backgroundExecutionWifiLockTitle =>
      _value('Wi-Fi performance lock', 'قفل أداء Wi-Fi');
  String get backgroundExecutionWifiLockHeld => _value('Held', 'مفعّل');
  String get backgroundExecutionWifiLockMissing => _value('Not held', 'غير مفعّل');
  String get backgroundExecutionNoGuarantee => _value(
        'These settings reduce common background restrictions but cannot prevent a force-stop, a manual system cleanup, or every vendor-specific shutdown. Enable unrestricted background use only when you need active screen-off sessions.',
        'تقلل هذه الإعدادات قيود الخلفية الشائعة، لكنها لا تمنع الإيقاف الإجباري أو التنظيف اليدوي من النظام أو جميع قرارات الشركة المصنعة. فعّل السماح غير المقيّد بالخلفية عند الحاجة إلى جلسات نشطة والشاشة مطفأة فقط.',
      );
  String get backgroundExecutionSettingsUnavailable => _value(
        'Android could not open the requested settings screen.',
        'تعذر على Android فتح شاشة الإعدادات المطلوبة.',
      );
  String get backgroundExecutionRefreshFailed => _value(
        'Could not read background execution status. Reopen the page and try again.',
        'تعذرت قراءة حالة التشغيل في الخلفية. أعد فتح الصفحة وحاول مجدداً.',
      );
  String get backgroundExecutionAndroidApi => _value('Android API', 'إصدار Android API');
  String get localMode => _value('LOCAL MODE', 'الوضع المحلي');
  String get localModeTitle => _value('Your admin workspace, in one place', 'مساحة الإدارة الخاصة بك في مكان واحد');
  String get localModeDescription => _value(
        'Manage router profiles and issued vouchers locally. External connections remain optional.',
        'أدر ملفات الراوتر والبطاقات الصادرة محلياً. تبقى الاتصالات الخارجية اختيارية.',
      );
  String get statsProfiles => _value('Router profiles', 'ملفات الراوتر');
  String get statsVouchers => _value('Available vouchers', 'البطاقات المتاحة');
  String get statsOperations => _value('Open operations', 'العمليات المفتوحة');
  String get statsHistory => _value('Audit events', 'سجلات التدقيق');
  String get quickActions => _value('Workspace sections', 'أقسام مساحة العمل');
  String get manageRouters => _value('Router profiles', 'ملفات الراوتر');
  String get manageRoutersSubtitle => _value('Connection details and profile settings', 'بيانات الاتصال وإعدادات الملفات');
  String get manageVouchers => _value('Issued vouchers', 'البطاقات الصادرة');
  String get manageVouchersSubtitle => _value('Manual entry and controlled import', 'الإدخال اليدوي والاستيراد المنضبط');
  String get recentActivity => _value('Recent activity', 'النشاط الأخير');
  String get emptyActivity => _value('No activity has been recorded yet.', 'لم يُسجّل أي نشاط حتى الآن.');
  String get dataFoundationNote => _value(
        'These totals come from the local database. Pull down to refresh after adding records.',
        'هذه الأرقام من قاعدة البيانات المحلية. اسحب للأسفل لتحديثها بعد إضافة السجلات.',
      );
  String get dashboardDataError => _value(
        'Local summary could not be loaded. Existing records have not been changed.',
        'تعذر تحميل ملخص البيانات المحلية. لم يتم تغيير السجلات الموجودة.',
      );
  String get safeScopeTitle => _value('Designed for authorized administration', 'مصمم للإدارة المصرح بها');
  String get safeScopeDescription => _value(
        'The app manages profiles and vouchers that have already been issued. Network validation will use an official admin API or an owner-controlled sandbox only.',
        'يدير التطبيق ملفات الراوتر والبطاقات الصادرة بالفعل. سيقتصر التحقق الشبكي على API إداري رسمي أو بيئة اختبار يملكها المستخدم.',
      );
  String get moduleComing => _value('FOUNDATION IN PROGRESS', 'القسم قيد التأسيس');
  String get routersDescription => _value(
        'Create, edit and organize multiple router profiles. Sensitive credentials are stored separately from profile metadata.',
        'إنشاء ملفات راوتر متعددة وتعديلها وتنظيمها. تُخزن بيانات الاعتماد الحساسة بصورة منفصلة عن المعلومات الوصفية.',
      );
  String get vouchersDescription => _value(
        'Keep an encrypted inventory of vouchers issued by a source you administer. Manual entry and validated imports are supported by the data layer.',
        'إدارة مخزون مشفر للبطاقات الصادرة من مصدر تملكه أو تديره. تدعم طبقة البيانات الإدخال اليدوي والاستيراد المتحقق منه.',
      );
  String get operationsDescription => _value(
        'Track authorized administrative jobs, progress and outcomes. No password guessing or automated bulk login attempts are part of this app.',
        'متابعة المهام الإدارية المصرح بها وتقدمها ونتائجها. لا يتضمن التطبيق تخمين كلمات المرور أو محاولات تسجيل الدخول الآلية الجماعية.',
      );
  String get sectionNextStep => _value('Next: connect the feature screens', 'الخطوة التالية: ربط شاشات الأقسام');
  String get versionLabel => _value('Version 0.9.0', 'الإصدار 0.9.0');

  String get routerProfilesTitle => _value('Router profiles', 'ملفات الراوتر');
  String get addRouter => _value('Add router', 'إضافة راوتر');
  String get editRouter => _value('Edit router', 'تعديل ملف الراوتر');
  String get routerName => _value('Profile name', 'اسم الملف');
  String get routerHost => _value('Host or IP address', 'اسم المضيف أو عنوان IP');
  String get routerProtocol => _value('Protocol', 'البروتوكول');
  String get httpProtocol => 'HTTP';
  String get httpsProtocol => 'HTTPS';
  String get port => _value('Port', 'المنفذ');
  String get description => _value('Description', 'الوصف');
  String get integrationKind => _value('Management type', 'نوع الإدارة');
  String get manualProfile => _value('Manual profile', 'ملف يدوي');
  String get officialAdminApi => _value('Official admin API', 'واجهة API إدارية رسمية');
  String get officialAdminApiNote => _value('This setting records your intent only. A documented HTTPS adapter must be installed before any network request can run.', 'يسجل هذا الخيار نوع التكامل فقط. يجب توفر موصل HTTPS موثق قبل تنفيذ أي طلب شبكي.');
  String get username => _value('Username', 'اسم المستخدم');
  String get password => _value('Password', 'كلمة المرور');
  String get apiToken => _value('API token', 'رمز API');
  String get credentialsOptionalNote => _value(
        'Credentials are optional and stored in Android secure storage, not in the router profile database. Leave them blank to keep the current credentials.',
        'بيانات الاعتماد اختيارية وتُحفظ في التخزين الآمن لنظام Android وليس في قاعدة بيانات ملفات الراوتر. اتركها فارغة للاحتفاظ بالبيانات الحالية.',
      );
  String get save => _value('Save', 'حفظ');
  String get cancel => _value('Cancel', 'إلغاء');
  String get retry => _value('Retry', 'إعادة المحاولة');
  String get delete => _value('Delete', 'حذف');
  String get routerDefaultBadge => _value('DEFAULT', 'افتراضي');
  String get setAsDefault => _value('Set as default', 'تعيين كافتراضي');
  String get defaultLabel => _value('DEFAULT', 'افتراضي');
  String get active => _value('Active', 'نشط');
  String get inactive => _value('Disabled', 'معطّل');
  String get noRouterProfiles => _value(
        'No router profiles yet. Add a profile to organize your router settings.',
        'لا توجد ملفات راوتر بعد. أضف ملفاً لتنظيم إعدادات الراوتر.',
      );
  String get routerNameRequired => _value('Enter a profile name.', 'أدخل اسم الملف.');
  String get routerHostRequired => _value('Enter a host or IP address.', 'أدخل اسم المضيف أو عنوان IP.');

  String get routerConnectionSection => _value('Basic connection information', 'معلومات الاتصال الأساسية');
  String get routerManagementSection => _value('Management connection', 'طريقة الإدارة');
  String get routerCredentialsSection => _value('Administrative credentials', 'بيانات الاعتماد الإدارية');
  String get routerProfileStateSection => _value('Profile status', 'حالة الملف');
  String get routerLegacyPortalFieldsNote => _value(
        'Legacy login paths, CSS selectors, strategy IDs and status indicators are now retained in the router profile for compatibility. They are stored as configuration only; this build does not execute the legacy WebView engine or custom scripts. Network verification still requires a documented HTTPS administrative API verifier.',
        'أصبحت مسارات الدخول ومحددات CSS ومعرّفات الاستراتيجيات ومؤشرات الحالة القديمة محفوظة ضمن ملف الراوتر للتوافق. تُحفظ كإعدادات فقط؛ هذا الإصدار لا يشغّل محرك WebView القديم أو السكربتات المخصصة. يظل التحقق الشبكي بحاجة إلى موصل موثق لواجهة API إدارية عبر HTTPS.',
      );
  String get routerLoginPath => _value('Login path', 'مسار تسجيل الدخول');
  String get routerStrategy => _value('Portal strategy', 'استراتيجية البوابة');
  String get routerPortalFieldsSection => _value('Login page field selectors', 'محددات حقول صفحة الدخول');
  String get routerStatusIndicatorsSection => _value('Success and failure indicators', 'مؤشرات النجاح والفشل');
  String get routerFixedDataSection => _value('Fixed data (optional)', 'بيانات ثابتة (اختياري)');
  String get routerFixedDataDescription => _value(
        'Legacy fixed values and additional profile settings. Passwords remain in Android secure storage.',
        'البيانات الثابتة والخيارات الإضافية للملف. تبقى كلمات المرور في التخزين الآمن لنظام Android.',
      );
  String get routerFixedUsername => _value('Fixed username', 'اسم المستخدم الثابت');
  String get routerSecretCredentialsSection => _value('Secret credentials', 'بيانات الاعتماد السرية');
  String get routerCustomJs => _value('Custom JavaScript (optional)', 'JavaScript مخصص (اختياري)');
  String get routerCustomJsNote => _value(
        'Stored to preserve the legacy profile field. It is not executed automatically.',
        'يُحفظ للمحافظة على حقل ملف الراوتر القديم، ولا يُنفذ تلقائياً.',
      );
  String get routerUsernameSelector => _value('Username selector', 'محدد اسم المستخدم');
  String get routerPasswordSelector => _value('Password selector', 'محدد كلمة المرور');
  String get routerSubmitSelector => _value('Submit selector', 'محدد زر الإرسال');
  String get routerLogoutSelector => _value('Logout selector', 'محدد تسجيل الخروج');
  String get routerSuccessIndicator => _value('Success indicator', 'مؤشر النجاح');
  String get routerFailureIndicator => _value('Failure indicator', 'مؤشر الفشل');
  String get routerAuthType => _value('Authentication type', 'نوع المصادقة');
  String get routerPasswordEnabled => _value('Submit a password', 'إرسال كلمة مرور');
  String get routerMd5Salt => _value('Legacy MD5 salt', 'ملح MD5 القديم');

  String get routerHostInvalid => _value('Enter a host only, without protocol, path or port.', 'أدخل اسم المضيف فقط دون البروتوكول أو المسار أو المنفذ.');
  String get routerPortInvalid => _value('Enter a port from 1 to 65535.', 'أدخل منفذاً بين 1 و65535.');
  String get usernamePasswordPairRequired => _value('Enter both username and password, or leave both blank.', 'أدخل اسم المستخدم وكلمة المرور معاً أو اتركهما فارغين.');
  String get confirmDeleteRouter => _value(
        'Delete this router profile? Its saved credentials will also be removed.',
        'هل تريد حذف ملف الراوتر؟ ستُحذف بيانات اعتماده المحفوظة أيضاً.',
      );
  String get routerSaved => _value('Router profile saved.', 'تم حفظ ملف الراوتر.');
  String get routerDeleted => _value('Router profile deleted.', 'تم حذف ملف الراوتر.');
  String get credentialsCleanupFailed => _value(
        'The profile was deleted, but its saved credential could not be removed from secure storage.',
        'تم حذف الملف، لكن تعذر إزالة بيانات اعتماده من التخزين الآمن.',
      );
  String get credentialsNotSaved => _value(
        'The profile was saved, but secure credentials could not be stored.',
        'تم حفظ الملف، لكن تعذر حفظ بيانات الاعتماد في التخزين الآمن.',
      );
  String get genericSaveError => _value('Could not save the router profile.', 'تعذر حفظ ملف الراوتر.');
  String get genericDeleteError => _value('Could not delete the router profile.', 'تعذر حذف ملف الراوتر.');
  String get loadingError => _value('Could not load router profiles.', 'تعذر تحميل ملفات الراوتر.');

  String get voucherInventoryTitle => _value('Voucher inventory', 'مخزون البطاقات');
  String get addVoucher => _value('Add issued voucher', 'إضافة بطاقة صادرة');
  String get importVouchers => _value('Import CSV / TXT', 'استيراد CSV / TXT');
  String get exportVouchers => _value('Export codes', 'تصدير الرموز');
  String get voucherCode => _value('Voucher code', 'رمز البطاقة');
  String get sourceLabel => _value('Source label', 'مصدر البطاقة');
  String get notes => _value('Notes', 'ملاحظات');
  String get searchVouchers => _value('Search masked code, source or notes', 'ابحث بالرمز المقنّع أو المصدر أو الملاحظات');
  String get allVouchers => _value('All', 'الكل');
  String get filterVoucherState => _value('Filter by state', 'تصفية حسب الحالة');
  String get noMatchingVouchers => _value('No vouchers match the current search or filter.', 'لا توجد بطاقات تطابق البحث أو التصفية الحالية.');
  String get availableVouchers => _value('Available', 'متاحة');
  String get assignedVouchers => _value('Assigned', 'مخصصة');
  String get archivedVouchers => _value('Archived', 'مؤرشفة');
  String get unknownVoucherState => _value('Unknown', 'غير محدد');
  String get verificationUnknown => _value('Not verified', 'غير متحقق');
  String get voucherInventoryEmpty => _value(
        'No issued vouchers have been added yet. Add a code manually or import a CSV/TXT file.',
        'لم تتم إضافة بطاقات صادرة بعد. أضف رمزاً يدوياً أو استورد ملف CSV/TXT.',
      );
  String get voucherAdded => _value('Issued voucher added.', 'تمت إضافة البطاقة الصادرة.');
  String get voucherDuplicate => _value('This code already exists in the local inventory.', 'هذا الرمز موجود مسبقاً في المخزون المحلي.');
  String get voucherSaveFailed => _value('The voucher could not be saved.', 'تعذر حفظ البطاقة.');
  String get voucherLoadFailed => _value('Could not load the voucher inventory.', 'تعذر تحميل مخزون البطاقات.');
  String get voucherCodeRequired => _value('Enter a voucher code.', 'أدخل رمز البطاقة.');
  String get revealVoucher => _value('Reveal code', 'إظهار الرمز');
  String get revealVoucherWarning => _value(
        'The full voucher code will be shown on screen. Continue only when you need to view or export this issued code.',
        'سيظهر رمز البطاقة كاملاً على الشاشة. تابع فقط عندما تحتاج إلى الاطلاع على البطاقة الصادرة.',
      );
  String get confirmReveal => _value('Show code', 'إظهار الرمز');
  String get hideCode => _value('Close', 'إغلاق');
  String get voucherCodeRevealed => _value('Full voucher code', 'رمز البطاقة الكامل');

  String get generateDrafts => _value('Generate voucher drafts', 'إنشاء دفعات بطاقات');
  String get generationTitle => _value('Voucher generation settings', 'إعدادات إنشاء البطاقات');
  String get generationDescription => _value(
        'Settings are saved separately for each router. Generated codes remain encrypted drafts until they are issued through the router administration system.',
        'تُحفظ الإعدادات بصورة مستقلة لكل راوتر. تبقى الرموز المنشأة مسودات مشفرة حتى يتم إصدارها عبر نظام إدارة الراوتر.',
      );
  String get generationRouter => _value('Router profile', 'ملف الراوتر');
  String get generationPrefix => _value('Prefix', 'البادئة');
  String get generationLength => _value('Code length', 'طول الرمز');
  String get generationCount => _value('Number of codes', 'عدد البطاقات');
  String get generationCharset => _value('Allowed characters', 'مجموعة المحارف');
  String get generationSaveSettings => _value('Save settings', 'حفظ الإعدادات');
  String get generationRun => _value('Generate draft batch', 'إنشاء دفعة مسودات');
  String get generationSaved => _value('Generation settings saved.', 'تم حفظ إعدادات الإنشاء.');
  String get generationCompleted => _value('Encrypted draft batch created.', 'تم إنشاء دفعة المسودات المشفرة.');
  String get generationFailed => _value('The draft batch could not be generated.', 'تعذر إنشاء دفعة المسودات.');
  String get generationNoRouters => _value('Add a router profile before generating codes.', 'أضف ملف راوتر قبل إنشاء البطاقات.');
  String get generationInvalidSettings => _value(
        'Check the prefix, length, quantity and unique character set.',
        'تحقق من البادئة والطول والعدد ومجموعة المحارف غير المكررة.',
      );
  String get generationDraftHistory => _value('Saved draft batches', 'دفعات المسودات المحفوظة');
  String get generationNoDrafts => _value('No draft batches have been created for this router.', 'لم تُنشأ دفعات مسودات لهذا الراوتر بعد.');
  String get generationDraftOnly => _value('Draft only — not issued on the router', 'مسودة فقط — لم تُصدر على الراوتر');
  String get generationBatchDetails => _value('Draft batch details', 'تفاصيل دفعة المسودات');
  String get generationExportDrafts => _value('Export draft codes', 'تصدير رموز المسودة');
  String get generationExportWarning => _value(
        'This exports the full codes in this draft batch. Exporting does not issue them on the router. Keep the file private.',
        'سيصدر هذا الملف الرموز الكاملة لهذه الدفعة. التصدير لا يعني إصدارها على الراوتر. احتفظ بالملف في مكان خاص.',
      );
  String get generationExported => _value('Draft codes exported.', 'تم تصدير رموز المسودة.');
  String get generationCodes => _value('Codes', 'البطاقات');
  String get generationPrefixLength => _value('Prefix / length', 'البادئة / الطول');
  String get generationCharacterSetInvalid => _value('Use unique visible characters only.', 'استخدم محارف ظاهرة وغير مكررة فقط.');
  String get generationFieldInvalid => _value('Enter a valid value.', 'أدخل قيمة صحيحة.');

  String get importFileTooLarge => _value('The selected file is larger than 5 MB.', 'حجم الملف المحدد أكبر من 5 ميغابايت.');
  String get importTooManyRows => _value('The selected file contains more than 5000 rows.', 'يحتوي الملف المحدد على أكثر من 5000 صف.');
  String get importUnsupportedFile => _value('Choose a CSV or TXT file.', 'اختر ملف CSV أو TXT.');
  String get importFileEmpty => _value('The selected file is empty or contains no voucher rows.', 'الملف المحدد فارغ أو لا يحتوي على صفوف بطاقات.');
  String get importFileInvalid => _value('The file could not be read as UTF-8 text. Save it as UTF-8 CSV or TXT and try again.', 'تعذر قراءة الملف كنص UTF-8. احفظه بصيغة UTF-8 CSV أو TXT ثم أعد المحاولة.');
  String get importStarted => _value('Importing issued vouchers…', 'جارٍ استيراد البطاقات الصادرة…');
  String get importCompleted => _value('Import completed', 'اكتمل الاستيراد');
  String get importFailed => _value('Import stopped before every row was processed.', 'توقف الاستيراد قبل معالجة جميع الصفوف.');
  String get importAccepted => _value('Added', 'تمت إضافتها');
  String get importDuplicates => _value('Duplicates', 'مكررة');
  String get importRejected => _value('Rejected', 'مرفوضة');
  String get importTotal => _value('Rows', 'الصفوف');
  String get importUnexpectedError => _value('The import stopped because local storage could not complete the operation.', 'توقف الاستيراد لأن التخزين المحلي لم يتمكن من إكمال العملية.');
  String get exportConfirmTitle => _value('Export voucher codes?', 'تصدير رموز البطاقات؟');
  String get exportConfirmBody => _value(
        'This creates a CSV file containing the full codes for up to 2000 recent vouchers. Keep the exported file private.',
        'سينشئ ذلك ملف CSV يتضمن الرموز الكاملة لما يصل إلى 2000 بطاقة حديثة. احتفظ بالملف المُصدّر في مكان خاص.',
      );
  String get exportCompleted => _value('Voucher CSV saved.', 'تم حفظ ملف CSV للبطاقات.');
  String get exportCancelled => _value('Export cancelled.', 'تم إلغاء التصدير.');
  String get exportFailed => _value('Could not export the voucher file.', 'تعذر تصدير ملف البطاقات.');
  String get noVouchersToExport => _value('There are no vouchers to export.', 'لا توجد بطاقات لتصديرها.');
  String get changeVoucherState => _value('Change inventory state', 'تغيير حالة المخزون');
  String get importedSource => _value('Imported', 'مستوردة');
  String get manualSource => _value('Manual entry', 'إدخال يدوي');
  String get importReportTitle => _value('Import summary', 'ملخص الاستيراد');
  String get processingFailedWarning => _value(
        'Some rows may remain unprocessed. Review the import batch in the audit section.',
        'قد تبقى بعض الصفوف دون معالجة. راجع دفعة الاستيراد في قسم التدقيق.',
      );

  String get operationTrackingOnly => _value(
        'This section records administrative task lifecycle only. It does not execute router or network jobs.',
        'يتابع هذا القسم دورة حياة المهام الإدارية فقط، ولا ينفذ مهاماً على الراوتر أو الشبكة.',
      );
  String get createOperation => _value('Create task record', 'إنشاء سجل مهمة');
  String get operationTitle => _value('Task title', 'عنوان المهمة');
  String get operationType => _value('Task type', 'نوع المهمة');
  String get operationSource => _value('Source or reference', 'المصدر أو المرجع');
  String get operationRouter => _value('Related router profile', 'ملف الراوتر المرتبط');
  String get noRouterSelected => _value('No router selected', 'دون ملف راوتر');
  String get operationTotalItems => _value('Total items (optional)', 'إجمالي العناصر (اختياري)');
  String get operationTitleRequired => _value('Enter a task title.', 'أدخل عنوان المهمة.');
  String get operationCountInvalid => _value('Enter a whole number zero or greater.', 'أدخل عدداً صحيحاً يساوي صفراً أو أكبر.');
  String get operationProgressInvalid => _value('Completed items cannot exceed the total count.', 'لا يمكن أن يتجاوز عدد العناصر المكتملة العدد الإجمالي.');
  String get operationCreated => _value('Task record created.', 'تم إنشاء سجل المهمة.');
  String get operationCreateFailed => _value('Could not create the task record.', 'تعذر إنشاء سجل المهمة.');
  String get operationUpdateFailed => _value('Could not update task tracking.', 'تعذر تحديث متابعة المهمة.');
  String get operationDetails => _value('Task details', 'تفاصيل المهمة');
  String get operationEvents => _value('Activity timeline', 'سجل الأحداث');
  String get noOperationEvents => _value('No events recorded yet.', 'لا توجد أحداث مسجلة بعد.');
  String get noOperations => _value(
        'No task records yet. Create a record to track an authorized administrative task.',
        'لا توجد سجلات مهام بعد. أنشئ سجلاً لمتابعة مهمة إدارية مصرح بها.',
      );
  String get filterOperations => _value('Filter tasks', 'تصفية المهام');
  String get allOperations => _value('All tasks', 'كل المهام');
  String get operationQueued => _value('Queued', 'في الانتظار');
  String get operationRunning => _value('In progress', 'قيد المتابعة');
  String get operationCompleted => _value('Completed', 'مكتملة');
  String get operationFailed => _value('Failed', 'فشلت');
  String get operationCancelled => _value('Cancelled', 'أُلغيت');
  String get operationStartTracking => _value('Start tracking', 'بدء المتابعة');
  String get operationUpdateProgress => _value('Update progress', 'تحديث التقدم');
  String get operationMarkCompleted => _value('Mark completed', 'تحديد كمكتملة');
  String get operationMarkFailed => _value('Mark failed', 'تحديد كفاشلة');
  String get operationCancel => _value('Cancel task', 'إلغاء المهمة');
  String get operationProgress => _value('Progress', 'التقدم');
  String get operationCompletedItems => _value('Completed items', 'العناصر المكتملة');
  String get operationTotalItemsLabel => _value('Total items', 'إجمالي العناصر');
  String get operationNote => _value('Add an event note', 'إضافة ملاحظة حدث');
  String get operationNoteRequired => _value('Enter a note.', 'أدخل ملاحظة.');
  String get operationConfirmCancel => _value(
        'Cancel this task record? The existing progress and events will be kept.',
        'هل تريد إلغاء سجل المهمة؟ سيبقى التقدم والأحداث السابقة محفوظة.',
      );
  String get operationConfirmFail => _value(
        'Mark this task as failed? The existing progress and events will be kept.',
        'هل تريد تحديد المهمة كفاشلة؟ سيبقى التقدم والأحداث السابقة محفوظة.',
      );
  String get operationStateReadOnly => _value(
        'This task is terminal and can no longer be changed.',
        'هذه المهمة منتهية ولا يمكن تغيير حالتها.',
      );
  String get operationNoExecution => _value(
        'No task is executed by this screen. It only records progress reported by an authorized process or by the administrator.',
        'هذه الشاشة لا تنفذ المهام بنفسها؛ بل تسجل التقدم الذي تبلّغ به عملية مصرح بها أو المسؤول.',
      );
  String get typeVoucherImport => _value('Voucher import', 'استيراد بطاقات');
  String get typeVoucherExport => _value('Voucher export', 'تصدير بطاقات');
  String get typeBackupRestore => _value('Backup / restore', 'نسخ احتياطي / استعادة');
  String get typeOfficialApiSync => _value('Official API sync', 'مزامنة API رسمية');
  String get typeProfileMaintenance => _value('Profile maintenance', 'صيانة الملفات');

  String get appLockTitle => _value('App lock', 'قفل التطبيق');
  String get appLockEnable => _value('Set up PIN', 'إعداد رمز PIN');
  String get appLockChange => _value('Change PIN', 'تغيير رمز PIN');
  String get appLockDisable => _value('Disable lock', 'تعطيل القفل');
  String get appLockCurrent => _value('Current PIN', 'رمز PIN الحالي');
  String get appLockNew => _value('New PIN', 'رمز PIN الجديد');
  String get appLockConfirm => _value('Confirm PIN', 'تأكيد رمز PIN');
  String get appLockPin => _value('PIN', 'رمز PIN');
  String get appLockUnlock => _value('Unlock', 'فتح القفل');
  String get appLockInvalid => _value('The PIN is incorrect.', 'رمز PIN غير صحيح.');
  String get appLockMismatch => _value('The PIN entries do not match.', 'رمزا PIN غير متطابقين.');
  String get appLockLength => _value('Use 6 to 10 digits.', 'استخدم من 6 إلى 10 أرقام.');
  String get appLockLocked => _value('Too many attempts. Wait before trying again.', 'محاولات كثيرة. انتظر قبل المحاولة مجدداً.');
  String get appLockUnavailable => _value('Secure lock storage is unavailable. The app remains locked.', 'التخزين الآمن للقفل غير متاح. سيبقى التطبيق مقفلاً.');
  String get appLockRetry => _value('Retry', 'إعادة المحاولة');
  String get appLockEnabled => _value('App lock enabled', 'قفل التطبيق مفعّل');
  String get appLockDisabled => _value('App lock disabled', 'قفل التطبيق غير مفعّل');
  String get appLockSaved => _value('PIN saved.', 'تم حفظ رمز PIN.');
  String get appLockRemoved => _value('App lock disabled.', 'تم تعطيل قفل التطبيق.');
  String get appLockBiometric => _value('Use fingerprint or face recognition', 'استخدام البصمة أو التعرّف على الوجه');
  String get appLockBiometricSubtitle => _value('Unlock with a biometric enrolled on this device.', 'فتح القفل باستخدام بصمة أو وجه مسجل على هذا الجهاز.');
  String get appLockBiometricReason => _value('Authenticate to unlock WiFi Card.', 'تحقق من هويتك لفتح تطبيق واي فاي كارد.');
  String get appLockBiometricCancel => _value('Cancel', 'إلغاء');
  String get appLockBiometricTryAgain => _value(
        'Biometric verification failed. Unlock your device screen if needed, then try again.',
        'تعذر التحقق بالبصمة. افتح قفل شاشة الجهاز عند الحاجة ثم أعد المحاولة.',
      );
  String get appLockBiometricPrompt => _value('Use your fingerprint or face to continue.', 'استخدم بصمتك أو وجهك للمتابعة.');
  String get appLockBiometricUsePin => _value('Use app PIN', 'استخدام رمز PIN');
  String appLockBiometricFailed(int remaining) => _value(
        'Biometric not recognized. $remaining attempts remain before PIN fallback.',
        'لم يتم التعرف على البصمة أو الوجه. تبقى $remaining محاولات قبل الانتقال إلى PIN.',
      );
  String get appLockBiometricFallback => _value(
        'Three biometric attempts failed. Continue with your app PIN.',
        'فشلت محاولات التحقق البيومتري الثلاث. تابع باستخدام رمز PIN الخاص بالتطبيق.',
      );
  String get appLockBiometricUnlock => _value('Unlock with biometrics', 'فتح القفل بالبصمة أو الوجه');
  String get appLockBiometricEnabled => _value('Biometric unlock enabled.', 'تم تفعيل الفتح بالبصمة أو الوجه.');
  String get appLockBiometricDisabled => _value('Biometric unlock disabled.', 'تم تعطيل الفتح بالبصمة أو الوجه.');
  String get appLockBiometricCancelled => _value('Biometric authentication was cancelled or not completed.', 'تم إلغاء التحقق البيومتري أو لم يكتمل.');
  String get appLockBiometricUnavailable => _value('No enrolled fingerprint or face is available on this device.', 'لا توجد بصمة أو بيانات وجه مسجلة ومتاحة على هذا الجهاز.');

  String get historySessions => _value('Test sessions', 'جلسات الفحص');
  String get historyActivity => _value('Activity log', 'سجل النشاط');
  String get searchHistorySessions => _value('Search sessions or routers', 'ابحث عن جلسة أو راوتر');
  String get historyRouterFilter => _value('Router filter', 'تصفية الراوتر');
  String get historyAllRouters => _value('All routers', 'كل الراوترات');
  String get historyTotalSessions => _value('Sessions', 'الجلسات');
  String get historyLastSession => _value('Last session', 'آخر جلسة');
  String get historyNoSessions => _value('No verification sessions have been saved yet.', 'لم تُحفظ جلسات تحقق بعد.');
  String get historySessionDetails => _value('Session details', 'تفاصيل الجلسة');
  String get historyResultFilter => _value('Result filter', 'تصفية النتائج');
  String get historyAllResults => _value('All results', 'كل النتائج');
  String get historyNoSessionItems => _value('No item-level results were saved for this session.', 'لا توجد نتائج محفوظة لكل بطاقة في هذه الجلسة.');
  String get searchHistoryResults => _value('Search masked codes or messages', 'ابحث بالرمز المقنّع أو الرسالة');
  String historyResultCount(int visible, int total) =>
      _value('$visible of $total results', '$visible من أصل $total نتيجة');
  String historyUnknownCount(int count) =>
      _value('Unknown: $count', 'غير محسوم: $count');

  String get historyPortalSessions => _value('Captive portal tests', 'اختبارات بوابة الدخول');
  String get historyApiSessions => _value('API verification', 'التحقق عبر API');
  String get historySessionType => _value('Session type', 'نوع الجلسة');
  String get historyAllSessionTypes => _value('All sessions', 'كل الجلسات');
  String get historyTwoDevices => _value('Valid on another device', 'صالحة ومستخدمة بجهازين');
  String get historyTechnical => _value('Technical / unresolved', 'تقنية / غير محسومة');
  String get historyTestedCards => _value('Tested cards', 'البطاقات التي جُرّبت');
  String get historyPendingCards => _value('Not yet tested', 'لم تُجرّب بعد');
  String get historyRequestedCards => _value('Requested cards', 'عدد البطاقات المطلوبة');
  String get historyBatchId => _value('Generation batch ID', 'معرّف دفعة التوليد');
  String get historyRouterId => _value('Router profile ID', 'معرّف ملف الراوتر');
  String get historyBatchPrefix => _value('Card prefix', 'بادئة البطاقات');
  String get historyBatchLength => _value('Card length', 'طول البطاقة');
  String get historyBatchCharset => _value('Character set', 'مجموعة المحارف');
  String get historySessionCreated => _value('Created', 'تاريخ الإنشاء');
  String get historySessionStarted => _value('Started', 'وقت البدء');
  String get historySessionFinished => _value('Finished', 'وقت الانتهاء');
  String get historySessionDuration => _value('Duration', 'المدة');
  String get historySessionMessage => _value('Operation message', 'رسالة العملية');
  String get historyVerifier => _value('Verifier', 'موصل التحقق');
  String get historyNoLegacyResults => _value('No card results have been recorded for this operation yet.', 'لم تُسجّل نتائج بطاقات لهذه العملية بعد.');
  String get historyStatusQueued => _value('Queued', 'في الانتظار');
  String get historyStatusRunning => _value('Running', 'قيد التشغيل');
  String get historyStatusPaused => _value('Paused', 'متوقفة مؤقتاً');
  String get historyStatusWaitingWifi => _value('Waiting for Wi-Fi', 'بانتظار Wi-Fi');
  String get historyStatusCompleted => _value('Completed', 'مكتملة');
  String get historyStatusPartial => _value('Partial', 'مكتملة جزئياً');
  String get historyStatusFailed => _value('Failed', 'فاشلة');
  String get historyStatusCancelled => _value('Cancelled', 'ملغاة');
  String get historyStatusIndeterminate => _value('Indeterminate', 'غير محسومة');
  String historyLegacyStatus(String status) => switch (status) {
        'queued' => historyStatusQueued,
        'running' => historyStatusRunning,
        'paused' => historyStatusPaused,
        'waiting_wifi' => historyStatusWaitingWifi,
        'completed' => historyStatusCompleted,
        'partial' => historyStatusPartial,
        'cancelled' => historyStatusCancelled,
        'indeterminate' => historyStatusIndeterminate,
        _ => historyStatusFailed,
      };
  String get historyTitle => _value('Test sessions', 'سجل العمليات');
  String get historyTab => _value('History', 'السجل');
  String get searchHistory => _value('Search activity history', 'ابحث في سجل النشاط');
  String get historySource => _value('Event source', 'مصدر الحدث');
  String get allHistory => _value('All sources', 'كل المصادر');
  String get auditHistory => _value('Audit events', 'أحداث التدقيق');
  String get operationHistory => _value('Operation events', 'أحداث المهام');
  String get historyLoadFailed => _value('Could not load test sessions.', 'تعذر تحميل جلسات الاختبار.');
  String get historyEmpty => _value('No activity has been recorded yet.', 'لم يتم تسجيل أي نشاط بعد.');
  String get historyNoMatches => _value('No sessions or results match this search.', 'لا توجد جلسات أو نتائج تطابق البحث.');
  String get historyDetails => _value('Event details', 'تفاصيل الحدث');
  String get historyEntityType => _value('Entity type', 'نوع العنصر');
  String get historyReference => _value('Reference', 'المعرّف المرجعي');
  String get historyAction => _value('Action', 'الإجراء');
  String get historyTime => _value('Time', 'الوقت');
  String get historyMetadata => _value('Additional details', 'تفاصيل إضافية');
  String get managementTools => _value('Management tools', 'أدوات الإدارة');
  String get dataManagementTitle => _value('Data management', 'إدارة البيانات');
  String get dataManagementRouters => _value('Router configuration', 'إدارة ملفات الراوترات');
  String get dataManagementRoutersDescription => _value('Add, edit and select router profiles.', 'إضافة ملفات الراوترات وتعديلها واختيارها.');
  String get dataManagementClearHistory => _value('Clear history', 'مسح السجل');
  String get dataManagementClearHistoryDescription => _value('Remove saved test sessions and activity records only.', 'حذف جلسات الاختبار وسجلات النشاط فقط.');
  String get dataManagementExportHistory => _value('Export results', 'تصدير النتائج');
  String get dataManagementExportDescription => _value('Save sessions and masked results as a JSON file.', 'حفظ الجلسات والنتائج المقنّعة في ملف JSON.');
  String get dataManagementConfirmClear => _value('This permanently removes saved session and activity history. Router profiles, vouchers and drafts remain untouched. Continue?', 'سيحذف هذا الإجراء جلسات الاختبار وسجل النشاط نهائياً. ستبقى ملفات الراوترات والبطاقات والمسودات كما هي. هل تريد المتابعة؟');
  String dataManagementCleared(int count) => _value('Removed $count history records.', 'تم حذف $count من سجلات التاريخ.');
  String get dataManagementNothingToClear => _value('There are no saved history records to remove.', 'لا توجد سجلات محفوظة لمسحها.');
  String get dataManagementExported => _value('History export saved.', 'تم حفظ ملف تصدير السجل.');
  String get dataManagementExportFailed => _value('Could not export history.', 'تعذر تصدير السجل.');
  String get dataManagementBusy => _value('Stop active sessions and operations before clearing history.', 'أوقف الجلسات والعمليات النشطة قبل مسح السجل.');
  String get dataManagementClearFailed => _value('Could not clear the history.', 'تعذر مسح السجل.');
  String get aboutGithub => _value('Project on GitHub', 'المشروع على GitHub');
  String get aboutGithubDescription => _value('Open the WiFi Card source repository.', 'فتح مستودع مصدر تطبيق WiFi Card.');
  String get aboutGithubLaunchFailed => _value('Could not open the repository link.', 'تعذر فتح رابط المستودع.');
  String get integrationsTitle => _value('Official API integrations', 'تكاملات API الرسمية');
  String get integrationsSubtitle => _value('Manage documented and authorized router connectors.', 'إدارة موصلات الراوتر الموثقة والمصرح بها.');
  String get integrationSafetyTitle => _value('Authorized connections only', 'الاتصالات المصرح بها فقط');
  String get integrationSafetyDescription => _value('Only a separately installed connector for a documented administrative API can make a request. The base app does not probe router login pages, guess credentials, or send bulk attempts. Credentials are read from secure storage only for the request and are never written to the audit log.', 'لا يمكن إجراء أي طلب إلا عبر موصل مستقل لواجهة API إدارية موثقة. لا يفحص التطبيق صفحات تسجيل الدخول ولا يخمّن بيانات الاعتماد ولا يرسل محاولات جماعية. تُقرأ بيانات الاعتماد من التخزين الآمن وقت الطلب فقط ولا تُكتب في سجل التدقيق.');
  String integrationAdapterCount(int count) => _value('Registered API adapters: ' + count.toString(), 'موصلات API المسجلة: ' + count.toString());
  String get integrationProfilesTitle => _value('Router profiles using an official API', 'ملفات الراوتر المحددة لاستخدام API رسمي');
  String get integrationProfilesLoadFailed => _value('Could not load router profiles.', 'تعذر تحميل ملفات الراوتر.');
  String get integrationNoProfiles => _value('No router profiles are configured for an official API yet.', 'لا توجد ملفات راوتر معدّة لاستخدام API رسمي حتى الآن.');
  String get integrationConnected => _value('Administrative access confirmed by the connector.', 'أكد الموصل صلاحية الوصول الإداري.');
  String get integrationAccessDenied => _value('The official API denied administrative access.', 'رفضت واجهة API الرسمية الوصول الإداري.');
  String get integrationUnavailable => _value('The connector or secure credential store is unavailable.', 'الموصل أو التخزين الآمن لبيانات الاعتماد غير متاح.');
  String get integrationAdapterMissing => _value('No compatible official API adapter is installed.', 'لا يوجد موصل API رسمي متوافق مثبت.');
  String get integrationCredentialsMissing => _value('Save administrative credentials in the router profile first.', 'احفظ بيانات الاعتماد الإدارية في ملف الراوتر أولاً.');
  String get integrationInsecureTransport => _value('HTTPS is required for official administrative API connections.', 'يلزم استخدام HTTPS لاتصالات API الإدارية الرسمية.');
  String get integrationProfileMissing => _value('The router profile could not be found.', 'تعذر العثور على ملف الراوتر.');
  String get integrationProfileInactive => _value('This router profile is disabled.', 'ملف الراوتر هذا معطّل.');
  String get integrationNotOfficial => _value('This profile is not configured for an official API.', 'ملف الراوتر غير معدّ لاستخدام API رسمي.');
  String get integrationCheckedAt => _value('Checked at', 'وقت الفحص');
  String get integrationCheckAccess => _value('Check admin access', 'فحص الوصول الإداري');
  String get diagnosticsTitle => _value('Diagnostics', 'التشخيص');
  String get diagnosticsSubtitle => _value('Review local storage and integration readiness.', 'مراجعة جاهزية التخزين المحلي والتكاملات.');
  String get diagnosticsPrivacyNote => _value('This report contains only local component status and app version. It excludes router addresses, account names, passwords, API tokens, and voucher codes.', 'يحتوي هذا التقرير على حالة المكونات المحلية وإصدار التطبيق فقط. ولا يتضمن عناوين الراوترات أو أسماء الحسابات أو كلمات المرور أو رموز API أو رموز البطاقات.');
  String get diagnosticDatabase => _value('Local database', 'قاعدة البيانات المحلية');
  String get diagnosticSecureStorage => _value('Secure storage', 'التخزين الآمن');
  String get diagnosticAppLock => _value('App lock', 'قفل التطبيق');
  String get diagnosticConnectors => _value('Admin API adapters', 'موصلات API الإدارية');
  String get diagnosticHealthy => _value('Available', 'متاح');
  String get diagnosticUnavailable => _value('Unavailable', 'غير متاح');
  String get diagnosticNotConfigured => _value('Not configured', 'غير معدّ');
  String get diagnosticRefresh => _value('Refresh report', 'تحديث التقرير');
  String get diagnosticCopy => _value('Copy safe report', 'نسخ التقرير المنقّح');
  String get diagnosticCopied => _value('Safe diagnostic report copied.', 'تم نسخ تقرير التشخيص المنقّح.');
  String get diagnosticLoadFailed => _value('Could not collect local diagnostics.', 'تعذر جمع معلومات التشخيص المحلية.');

  String get verificationStandby => _value('STANDBY', 'في وضع الاستعداد');
  String get verificationProgressLabel => _value('Progress', 'التقدم');
  String get testPreviewStandby => _value('STANDBY', 'في وضع الاستعداد');
  String get testPreviewTitle => _value('Live WebView preview', 'بث الشاشة المباشر');
  String get testPreviewUnavailable => _value('Preview unavailable in this build', 'المعاينة غير متاحة في هذا الإصدار');
  String get testPreviewUnavailableDescription => _value(
        'The legacy WebView capture engine has not been restored yet. This panel is intentionally idle; it does not display a simulated router page.',
        'لم تتم استعادة محرك التقاط WebView القديم بعد. تبقى هذه المساحة في وضع الاستعداد ولا تعرض صفحة راوتر وهمية.',
      );

  String get verificationTitle => _value('Authorized verification', 'التحقق المصرح');
  String get verificationNotificationTitle =>
      _value('Wi-Fi Card verification', 'التحقق من بطاقات Wi-Fi');
  String get verificationNotificationRunning =>
      _value('Verification session is running', 'جلسة التحقق قيد التشغيل');
  String get verificationNotificationPaused =>
      _value('Paused at a safe checkpoint', 'متوقفة مؤقتاً عند نقطة آمنة');
  String get verificationNotificationWaitingWifi =>
      _value('Waiting for Wi-Fi', 'بانتظار اتصال Wi-Fi');
  String get verificationNotificationCancelling =>
      _value('Cancellation requested', 'تم طلب إلغاء الجلسة');
  String get verificationNotificationCompleted =>
      _value('Verification completed', 'اكتمل التحقق');
  String get verificationNotificationInterrupted =>
      _value('Session interrupted', 'انقطعت الجلسة');
  String get verificationNotificationInterruptedBody =>
      _value('Open the app to review saved results. No network request will be replayed automatically.', 'افتح التطبيق لمراجعة النتائج المحفوظة. لن يُعاد إرسال أي طلب شبكة تلقائياً.');
  String get verificationNotificationPause => _value('Pause', 'إيقاف مؤقت');
  String get verificationNotificationResume => _value('Resume', 'استئناف');
  String get verificationNotificationCancel => _value('Cancel', 'إلغاء');
  String get verificationNotificationDismiss => _value('Dismiss', 'إخفاء');
  String get verificationNotificationPermissionDenied =>
      _value('Allow notifications to run a session with persistent controls.', 'اسمح بالإشعارات لتشغيل الجلسة مع أدوات التحكم الدائمة.');
  String get verificationForegroundUnavailable =>
      _value('Android could not start the foreground session service.', 'تعذر على Android بدء خدمة الجلسة الأمامية.');
  String get verificationLiveProgress => _value('Live session progress', 'تقدم الجلسة المباشر');
  String verificationProgressCount(int completed, int requested) =>
      _value('$completed of $requested completed', 'اكتمل $completed من $requested');
  String get verificationPause => _value('Pause', 'إيقاف مؤقت');
  String get verificationResume => _value('Resume', 'استئناف');
  String get verificationCancelAfterCurrent =>
      _value('Cancel after current request', 'الإلغاء بعد الطلب الحالي');
  String get verificationPaused =>
      _value('Paused at a safe checkpoint', 'متوقف مؤقتاً عند نقطة آمنة');
  String get verificationWaitingForWifi =>
      _value('Waiting for Wi-Fi before the next request', 'بانتظار Wi-Fi قبل الطلب التالي');
  String get verificationCancelling =>
      _value('Cancelling at the next safe checkpoint', 'سيتم الإلغاء عند نقطة التوقف الآمنة التالية');
  String get verificationCancelled =>
      _value('Session cancelled. Recorded results were kept.', 'أُلغيت الجلسة مع الاحتفاظ بالنتائج المسجلة.');
  String get verificationWifiRequired =>
      _value('Connect to Wi-Fi before starting verification.', 'اتصل بشبكة Wi-Fi قبل بدء التحقق.');
  String get verificationAlreadyRunning =>
      _value('A verification session is already running.', 'توجد جلسة تحقق قيد التشغيل بالفعل.');
  String get verificationDescription => _value(
        'Verify only vouchers with confirmed issuance, using a registered HTTPS administrative verifier. This does not submit codes to captive-portal login forms.',
        'تحقق فقط من البطاقات التي تأكد إصدارها، عبر موصل تحقق إداري HTTPS مسجل. لا يرسل هذا القسم الرموز إلى نماذج بوابات الدخول.',
      );
  String get verificationRouter => _value('Router profile', 'ملف الراوتر');
  String get verificationChooseRouter => _value('Choose router', 'اختر الراوتر');
  String get verificationNoRouters => _value('No active official-API router profiles are available.', 'لا توجد ملفات راوتر نشطة ومعدة لاستخدام API رسمي.');
  String get verificationNoVouchers => _value('No provider-confirmed vouchers exist for this router.', 'لا توجد بطاقات مؤكدة الإصدار لهذا الراوتر.');
  String get verificationNoVerifier => _value(
        'The legacy WebView testing engine has not been ported. This screen requires a compatible documented HTTPS administrative-API verifier, and none is registered.',
        'محرك الاختبار القديم المعتمد على WebView لم يُنقل إلى النسخة الجديدة بعد. هذه الشاشة تتطلب موصل تحقق متوافقاً لواجهة API إدارية موثقة عبر HTTPS، ولا يوجد موصل مسجل حالياً.',
      );
  String get verificationStart => _value('Verify selected vouchers', 'التحقق من البطاقات المحددة');
  String get verificationSelectFirst => _value('Select at least one issued voucher.', 'حدد بطاقة صادرة واحدة على الأقل.');
  String get verificationMaxSelection => _value('Select no more than 500 vouchers per session.', 'لا تحدد أكثر من 500 بطاقة في الجلسة الواحدة.');
  String get verificationSessions => _value('Recent verification sessions', 'جلسات التحقق الأخيرة');
  String get verificationNoSessions => _value('No verification sessions have been recorded.', 'لم يتم تسجيل جلسات تحقق بعد.');
  String get verificationLoadFailed => _value('Could not load verification sessions or issued vouchers.', 'تعذر تحميل جلسات التحقق أو البطاقات الصادرة.');
  String get verificationComplete => _value('Verification completed.', 'اكتمل التحقق.');
  String get verificationPartial => _value('Verification completed with unresolved results.', 'اكتمل التحقق مع وجود نتائج غير محسومة.');
  String get verificationIndeterminate => _value('The provider response was incomplete or the connection outcome is unknown. No retry was sent.', 'كانت استجابة الموصل غير مكتملة أو نتيجة الاتصال غير محسومة. لم تتم إعادة المحاولة.');
  String get verificationFailed => _value('The verification operation could not be completed.', 'تعذر إكمال عملية التحقق.');
  String get verificationStatusRunning => _value('Running', 'قيد التنفيذ');
  String get verificationStatusCompleted => _value('Completed', 'مكتملة');
  String get verificationStatusPartial => _value('Partial', 'جزئية');
  String get verificationStatusIndeterminate => _value('Indeterminate', 'غير محسومة');
  String get verificationStatusFailed => _value('Failed', 'فشلت');
  String get verificationValid => _value('Valid', 'صالحة');
  String get verificationInvalid => _value('Invalid', 'غير صالحة');
  String get verificationSuspended => _value('Suspended', 'موقوفة');
  String get verificationResultUnknown => _value('Unknown', 'غير محسومة');
  String get verificationSelectedCount => _value('Selected', 'المحدد');

  String get homeConnectionStatus => _value('Wi-Fi connection', 'حالة اتصال Wi-Fi');
  String get homeWifiConnected => _value('Connected to Wi-Fi', 'متصل بشبكة Wi-Fi');
  String get homeWifiDisconnected => _value('Wi-Fi is disconnected', 'اتصال Wi-Fi غير متاح');
  String get homeWifiUnknown => _value('Connection status unavailable', 'تعذر قراءة حالة الاتصال');
  String get homeWifiConnectedDescription => _value('The device has an active Wi-Fi connection.', 'تم رصد اتصال Wi-Fi نشط على الجهاز.');
  String get homeWifiDisconnectedDescription => _value('Connect the device to the target router Wi-Fi network.', 'اتصل بشبكة Wi-Fi الخاصة بالراوتر المستهدف.');

  String get homeCopyRouterAddress => _value('Copy router address', 'نسخ عنوان الراوتر');
  String get homeRouterAddressCopied => _value('Router address copied.', 'تم نسخ عنوان الراوتر.');

  String get homeActiveRouter => _value('Active router profile', 'ملف الراوتر النشط');
  String get homeSelectRouter => _value('Select target router', 'اختر الراوتر المستهدف');
  String get homeGenerationSettings => _value('Voucher generation settings', 'إعدادات إنشاء البطاقات');
  String get homeGenerateDrafts => _value('Generate draft batch', 'إنشاء دفعة مسودات');
  String get homeLatestBatch => _value('Latest saved draft batch', 'آخر دفعة مسودات محفوظة');
  String get homeVerificationStatistics => _value('Recorded verification results', 'إحصاءات نتائج التحقق المسجلة');
  String get homeTotalResults => _value('Total results', 'إجمالي النتائج');
  String get homeInvalidResults => _value('Invalid', 'غير صالحة');
  String get homeLiveActivity => _value('Recent activity log', 'سجل النشاط الأخير');
  String get homeTestEngineNotice => _value('The legacy live WebView test engine is not part of this build yet. Draft generation is local only; it does not submit codes to a router.', 'محرك الاختبار الحي القديم المعتمد على WebView لم يُعد بناؤه في هذه النسخة بعد. إنشاء المسودات محلي فقط ولا يرسل الرموز إلى الراوتر.');
  String get homeUnknownResults => _value('Unknown results', 'نتائج غير محسومة');
  String get homeSavedDrafts => _value('Saved draft codes', 'المسودات المحفوظة');
  String get homeVerificationControls =>
      _value('Verification controls', 'أدوات التحكم في التحقق');
  String get homePrepareVerification =>
      _value('Open verification setup', 'فتح إعدادات التحقق');
  String get homeStartTest =>
      _value('Start testing process', 'بدء عملية الاختبار');
  String get homeSelectIssuedVouchers =>
      _value('Select issued vouchers', 'اختر البطاقات الصادرة');
  String get testStartFromHome =>
      _value('Start testing', 'بدء الاختبار');
  String get legacyEngineSettingsTitle => _value('Legacy test engine', 'محرك الاختبار القديم');
  String get legacyPreloadLabel => _value('Preload WebView pages', 'تحميل صفحات WebView مسبقاً');
  String get legacyPreloadDescription => _value(
        'Prepare up to three additional WebView pages; the primary page is separate. Stateful Motasem portals remain single-window for session safety.',
        'تجهيز ما يصل إلى ثلاث صفحات WebView إضافية، بخلاف الصفحة الأساسية. بوابة معتصم ذات الجلسة المشتركة تبقى على نافذة واحدة حفاظاً على سلامة الجلسة.',
      );
  String get legacyWorkerCountLabel => _value('Additional WebView pages', 'عدد صفحات WebView الإضافية');
  String get legacyPreloadCountHint => _value(
        'Total pages = 1 primary page + the selected additional pages.',
        'الإجمالي = صفحة النظام الأساسية + عدد الصفحات الإضافية المحدد.',
      );
  String get legacyPageLoadDelayLabel => _value('Page load timeout', 'مهلة تحميل الصفحة');
  String get legacyCardTestDelayLabel => _value('Card result timeout', 'مهلة نتيجة البطاقة');
  String get legacyResultDrivenMode => _value('System mode', 'نظامي');
  String get legacyTimedMode => _value('Fixed time limit', 'مهلة زمنية محددة');
  String get legacyPageLoadResultSummary => _value(
        'Waits until the login page is actually ready.',
        'ينتظر حتى تصبح صفحة الدخول جاهزة فعلياً.',
      );
  String get legacyPageLoadTimedSummary => _value(
        'Uses the selected time, but never injects before readiness.',
        'يلتزم بالمهلة المحددة ولا يحقن قبل جاهزية الصفحة.',
      );
  String get legacyPageLoadResultDetails => _value(
        'The engine checks that the router page has completed loading and the login form is present before any card is submitted.',
        'يتحقق المحرك من اكتمال تحميل صفحة الراوتر وظهور نموذج الدخول فعلياً قبل إرسال أي بطاقة.',
      );
  String get legacyPageLoadTimedDetails => _value(
        'The selected time is only a maximum page-loading window. If the login form is not ready when it expires, the session stops before injecting the current card.',
        'المدة المحددة هي أقصى نافذة لانتظار تحميل الصفحة فقط. إذا لم يصبح نموذج الدخول جاهزاً عند انتهائها، تتوقف الجلسة قبل حقن البطاقة الحالية.',
      );
  String get legacyCardResultResultSummary => _value(
        'Waits for a final result from the router.',
        'ينتظر ظهور نتيجة نهائية من الراوتر.',
      );
  String get legacyCardResultTimedSummary => _value(
        'Stops at the current card if its result remains unknown.',
        'يتوقف عند البطاقة الحالية إذا بقيت نتيجتها غير محسومة.',
      );
  String get legacyCardResultResultDetails => _value(
        'After submission, the engine keeps observing the portal until it confirms success or failure. A button click or form dispatch alone is not treated as a result.',
        'بعد الإرسال يواصل المحرك مراقبة البوابة حتى تؤكد النجاح أو الفشل. النقر على زر الإرسال أو تنفيذ النموذج وحده لا يُعد نتيجة.',
      );
  String get legacyCardResultTimedDetails => _value(
        'The selected time is the result-observation window. If no final portal response appears before it expires, the current card remains unresolved, is not counted as tested, and the next card is not started.',
        'المدة المحددة هي نافذة مراقبة نتيجة البطاقة. إذا لم يصل رد نهائي من البوابة قبل انتهائها، تبقى البطاقة الحالية غير محسومة ولا تُحتسب كمجرّبة ولا يبدأ اختبار البطاقة التالية.',
      );
  String get legacyScreenshotDelayLabel => _value('Preview refresh interval', 'فاصل تحديث المعاينة');
  String get legacyVibrateLabel => _value('Vibrate on success', 'اهتزاز عند النجاح');
  String get legacySoundLabel => _value('Sound on success', 'صوت عند النجاح');
  String get legacySoundDescription => _value(
        'Plays sound-notification.mp3 through media volume, even in silent or vibrate mode.',
        'يشغّل الملف sound-notification.mp3 عبر مستوى صوت الوسائط، حتى في وضع الصامت أو الاهتزاز.',
      );
  String get legacySoundPreviewLabel =>
      _value('Preview success sound', 'معاينة صوت النجاح');
  String get legacySoundPreviewDescription => _value(
        'Play the same success tone now, even when automatic success sound is turned off.',
        'شغّل نغمة النجاح نفسها الآن، حتى عند إيقاف صوت النجاح التلقائي.',
      );
  String get legacySoundPreviewUnavailable => _value(
        'The preview could not be played. Check the device audio volume and ringer mode.',
        'تعذّر تشغيل المعاينة. تحقق من مستوى صوت الجهاز ووضع الرنين.',
      );
  String get legacySecondsSuffix => _value('seconds', 'ثانية');
  String get legacyEngineSettingsSaved => _value('Test engine settings saved.', 'تم حفظ إعدادات محرك الاختبار.');
  String get legacyTestResultsTitle => _value('Latest card results', 'آخر نتائج البطاقات');
  String get legacyTestPreviewTitle => _value('Live router page', 'صفحة الراوتر الحية');
  String get legacyTestPreviewWaiting => _value(
        'The router page preview appears when the WebView is ready.',
        'ستظهر معاينة صفحة الراوتر عند جاهزية WebView.',
      );
  String get legacyTestStandby => _value('Ready to test', 'جاهز للاختبار');
  String get legacyTestPause => _value('Pause', 'إيقاف مؤقت');
  String get legacyTestResume => _value('Resume', 'استئناف');
  String get legacyTestCancel => _value('Stop test', 'إيقاف الاختبار');
  String get legacyTestCancelConfirmTitle =>
      _value('Cancel the current test?', 'هل تريد إلغاء عملية الاختبار الحالية؟');
  String get legacyTestCancelConfirmMessage => _value(
        'The running test will stop. Results already recorded will remain saved.',
        'ستتوقف عملية الاختبار الجارية، وستبقى النتائج التي تم تسجيلها محفوظة.',
      );
  String get legacyTestNoActiveSession => _value('No active test session.', 'لا توجد جلسة اختبار نشطة.');
  String legacyTestStarted(int count) => _value(
        'Started testing $count generated vouchers.',
        'بدأ اختبار $count بطاقة مولّدة.',
      );
  String legacyTestCounters(int completed, int total, int success, int failure, int technical) =>
      _value(
        '$completed / $total • Success: $success • Failure: $failure • Technical: $technical',
        '$completed / $total • ناجحة: $success • فاشلة: $failure • أخطاء تقنية: $technical',
      );
  String get legacyTestManualRouterRequired => _value(
        'Choose a manual router profile to use the legacy captive-portal test engine.',
        'اختر ملف راوتر يدوي لاستخدام محرك اختبار بوابة الدخول القديم.',
      );
  String get legacyTestPasswordRequired => _value(
        'This router profile requires a fixed password. Save the password in the router profile first.',
        'ملف الراوتر يتطلب كلمة مرور ثابتة. احفظ كلمة المرور في ملف الراوتر أولاً.',
      );

  String get homeStopSession => _value('Stop session', 'إيقاف الجلسة');
  String get homeStartVerificationNote => _value(
        'Choose provider-confirmed issued vouchers on the Test screen. A session starts only after you select them and press Verify selected vouchers.',
        'اختر البطاقات المؤكد إصدارها من صفحة التجربة. لا تبدأ الجلسة إلا بعد تحديدها والضغط على زر التحقق من البطاقات المحددة.',
      );
  String get homeCancelConfirmTitle =>
      _value('Stop the current session?', 'هل تريد إيقاف الجلسة الحالية؟');
  String get homeCancelConfirmMessage => _value(
        'Cancellation takes effect after the current administrative request returns. The request will not be repeated.',
        'يُنفذ الإلغاء بعد عودة طلب الإدارة الحالي. ولن يُعاد إرسال الطلب مرة أخرى.',
      );
  String get homeCancellationRequested => _value(
        'Cancellation requested. It will take effect at the next safe checkpoint.',
        'تم طلب الإلغاء، وسيُنفذ عند نقطة التوقف الآمنة التالية.',
      );
  String get homeSessionPreparing =>
      _value('Preparing authorized session', 'جارٍ تجهيز جلسة التحقق المصرح');
  String get homeSessionProgress =>
      _value('Current verification progress', 'تقدم عملية التحقق الحالية');
  String get testStatusTitle => _value('Test status', 'حالة الاختبار');
  String get testReturnHome => _value('Return to Home', 'العودة إلى الرئيسية');
  String get testPreviewPreparing => _value('PREPARING', 'جارٍ التجهيز');
  String get testPreviewVerifying => _value('VERIFYING', 'جارٍ التحقق');
  String get testPreviewPaused => _value('PAUSED', 'متوقف مؤقتاً');
  String get testPreviewWaiting => _value('WAITING', 'بانتظار الاتصال');
  String get testPreviewStopping => _value('STOPPING', 'جارٍ الإيقاف');
  String get testPreviewDone => _value('DONE', 'اكتمل');
  String get testPreviewCancelled => _value('CANCELLED', 'أُلغي');
  String get testPreviewFailed => _value('FAILED', 'فشل');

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

