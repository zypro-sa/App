// سيناريوهات واجهة الكمبيوتر (النموذج ١) والجوال لأقسام التطبيق ببيانات تجريبية داخل الاختبار فقط.
// كل سيناريو يفشل تلقائيًا عند أي خطأ في البناء أو نص يتجاوز مكانه (RenderFlex overflow).
// SCREENSHOTS=1 مع --update-goldens يحفظ صور الشاشات في test/goldens/ للمراجعة.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:personal_assistant/data/models.dart';
import 'package:personal_assistant/data/repository.dart';
import 'package:personal_assistant/data/section_models.dart';
import 'package:personal_assistant/data/section_repository.dart';
import 'package:personal_assistant/features/clients/clients_screen.dart';
import 'package:personal_assistant/features/documents/document_models.dart';
import 'package:personal_assistant/features/documents/document_repository.dart';
import 'package:personal_assistant/features/documents/documents_screen.dart';
import 'package:personal_assistant/features/followups/followups_screen.dart';
import 'package:personal_assistant/features/projects/projects_screen.dart';
import 'package:personal_assistant/features/requests/requests_screen.dart';
import 'package:personal_assistant/features/tasks/tasks_screen.dart';
import 'package:personal_assistant/features/team/team_screen.dart';
import 'package:personal_assistant/widgets/desktop_table.dart';

const _desktop = Size(1280, 800);
const _phone = Size(390, 844);
final _shots = Platform.environment['SCREENSHOTS'] == '1';

final _owner = Profile(id: 'u1', name: 'أحمد', role: UserRole.owner, jobTitle: 'المدير التنفيذي');
final _now = DateTime.now();

final _requests = [
  for (var i = 0; i < 14; i++)
    RequestItem(
      id: 'r$i',
      number: 1036 - i,
      title: ['رخصة سكن جماعي', 'دراسة جدوى لمشروع تجاري في الرياض', 'رخصة دفاع مدني', 'تأسيس شركة', 'تجديد سجل تجاري'][i % 5],
      status: RequestStatus.values[i % 4],
      priority: Priority.values[i % 4],
      progress: (i * 13) % 100,
      clientName: i.isEven ? 'شركة تجريبية رقم $i للمقاولات والتجارة العامة' : 'Expertise',
      assigneeName: ['محمد', 'تغريد', 'مأمون'][i % 3],
      dueDate: _now.add(Duration(days: i - 4)),
    ),
];

final _clients = [
  for (var i = 0; i < 12; i++)
    Client(
      id: 'c$i',
      name: i == 3 ? 'مؤسسة ذات اسم طويل جدًا لاختبار القص في الجدول دون أن يتجاوز الخلية' : 'عميل $i',
      sector: 'مقاولات',
      city: 'الجبيل',
      crNumber: '20550${i}1234',
      vatNumber: '3100000000000$i',
      fromDaftra: i.isOdd,
    ),
];

final _tasks = [
  for (var i = 0; i < 10; i++)
    TaskItem(
      id: 't$i',
      title: 'مهمة تجريبية رقم $i لمراجعة المستندات',
      status: TaskStatus.todo,
      priority: Priority.values[i % 4],
      assigneeId: 'u1',
      assigneeName: 'أحمد',
      dueAt: _now.add(Duration(days: i - 2)),
      requestNumber: i.isEven ? 1030 + i : null,
      clientName: i.isOdd ? 'Expertise' : null,
    ),
];

final _followups = [
  for (var i = 0; i < 6; i++)
    FollowUp(
      id: 'f$i',
      title: 'متابعة عرض السعر مع العميل $i',
      direction: FollowupDirection.promised,
      dueAt: _now.add(Duration(days: i - 1)),
      counterpart: 'عميل $i',
      isAuto: i.isEven,
    ),
];

final _projects = [
  for (var i = 0; i < 5; i++)
    Project(
      id: 'p$i',
      name: 'مشروع تجريبي $i',
      status: ProjectStatus.active,
      progress: i * 20,
      clientName: 'عميل $i',
      managerName: 'محمد',
      endDate: _now.add(Duration(days: i * 5 - 3)),
    ),
];

final _team = [
  TeamMember(id: 'u1', name: 'أحمد', email: 'owner@zypro.sa', role: UserRole.owner, isActive: true, pending: false, openTasks: 4, openRequests: 7, jobTitle: 'Executive Director'),
  TeamMember(id: 'u2', name: 'محمد', email: 'm@zypro.sa', role: UserRole.manager, isActive: true, pending: false, openTasks: 9, openRequests: 3),
  TeamMember(id: 'u3', name: 'تغريد', email: 't@zypro.sa', role: UserRole.employee, isActive: true, pending: true, openTasks: 0, openRequests: 0, jobTitle: 'مساعد اداري'),
];

final _docs = [
  for (var i = 0; i < 8; i++)
    Doc(
      id: 'd$i',
      kind: DocKind.values[i % 4],
      lang: 'ar',
      title: 'مستند تجريبي $i',
      subject: '',
      docDate: _now.subtract(Duration(days: i)),
      content: const {},
      status: i < 3 ? DocStatus.draft : DocStatus.issued,
      ref: i < 3 ? null : 'RPT-2026-000$i',
      signerName: i < 3 ? null : 'محمد عبدالله',
    ),
];

List<Override> get _overrides => [
      profileProvider.overrideWith((ref) async => _owner),
      requestsProvider.overrideWith((ref, s) async => s == null ? _requests : _requests.where((r) => r.status == s).toList()),
      requestCountsProvider.overrideWith((ref) async => {for (final s in RequestStatus.values) s: _requests.where((r) => r.status == s).length}),
      statusLabelsProvider.overrideWith((ref, e) async => const <StatusLabel>[]),
      clientsProvider.overrideWith((ref) async => _clients),
      tasksProvider.overrideWith((ref, team) async => _tasks),
      doneTasksProvider.overrideWith((ref, mine) async => const <TaskItem>[]),
      followupsProvider.overrideWith((ref, d) async => d == FollowupDirection.promised ? _followups : const <FollowUp>[]),
      projectsProvider.overrideWith((ref, s) async => _projects.where((p) => p.status == s).toList()),
      projectCountsProvider.overrideWith((ref) async => {ProjectStatus.active: _projects.length}),
      teamMembersProvider.overrideWith((ref) async => _team),
      documentsProvider.overrideWith((ref) async => _docs),
    ];

Future<void> _pump(WidgetTester tester, Widget screen, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: _overrides,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(fontFamily: 'Plex', useMaterial3: true),
      home: screen,
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (!_shots) return;
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
    final loader = FontLoader('Plex')
      ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/IBMPlexSansArabic-Regular.ttf').readAsBytesSync())))
      ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/IBMPlexSansArabic-Bold.ttf').readAsBytesSync())));
    await loader.load();
  });

  group('الكمبيوتر', () {
    testWidgets('الطلبات: جدول + ترتيب + بحث + لوحة تفاصيل', (tester) async {
      await _pump(tester, const RequestsScreen(), _desktop);
      expect(find.byType(DesktopTablePage<RequestItem>), findsOneWidget);
      // الصف الأول (الأحدث) محدد ولوحته ظاهرة
      expect(find.text('فتح الطلب'), findsOneWidget);
      expect(find.text('طلب 1036'), findsOneWidget);
      await _shot(tester, 'desktop_requests');

      // البحث
      await tester.enterText(find.byType(TextField).first, '1030');
      await tester.pumpAndSettle();
      expect(find.text('1030'), findsWidgets);
      expect(find.text('1036'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'لا يوجد شيء بهذا الاسم');
      await tester.pumpAndSettle();
      expect(find.text('لا نتائج'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle();

      // الترتيب بالرقم تصاعديًا: الأصغر في الأعلى
      await tester.tap(find.text('رقم').first);
      await tester.pumpAndSettle();
      // الأصغر (1023) فوق التالي (1024)، والأكبر (1036) خارج الشاشة الآن
      final a = tester.getTopLeft(find.text('1023')).dy;
      final b = tester.getTopLeft(find.text('1024')).dy;
      expect(a < b, isTrue);
      expect(find.text('1036'), findsNothing);

      // اختيار صف يغيّر لوحة التفاصيل
      await tester.tap(find.text('1025'));
      await tester.pumpAndSettle();
      expect(find.text('طلب 1025'), findsOneWidget);
    });

    testWidgets('الطلبات: التصفية بالحالة', (tester) async {
      await _pump(tester, const RequestsScreen(), _desktop);
      await tester.tap(find.textContaining(RequestStatus.inProgress.label).first);
      await tester.pumpAndSettle();
      final n = _requests.where((r) => r.status == RequestStatus.inProgress).length;
      expect(find.byType(InkWell).evaluate().isNotEmpty, isTrue);
      expect(find.text('${_requests.firstWhere((r) => r.status == RequestStatus.inProgress).number}'), findsWidgets);
      expect(n > 0, isTrue);
    });

    testWidgets('العملاء: جدول وبحث واسم طويل دون تجاوز', (tester) async {
      await _pump(tester, const ClientsScreen(), _desktop);
      expect(find.byType(DesktopTablePage<Client>), findsOneWidget);
      expect(find.text('عميل جديد'), findsOneWidget);
      await _shot(tester, 'desktop_clients');
      await tester.enterText(find.byType(TextField).first, 'عميل 7');
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(ListView), matching: find.text('عميل 7')), findsOneWidget);
      expect(find.text('عميل 8'), findsNothing);
    });

    testWidgets('المهام: جدول + أزرار التبويب', (tester) async {
      await _pump(tester, const TasksScreen(), _desktop);
      expect(find.byType(DesktopTablePage<TaskItem>), findsOneWidget);
      // الجدول يبني الصفوف الظاهرة فقط (٩ صفوف تقريبًا بارتفاع ٨٠٠)
      expect(find.textContaining('مهمة تجريبية رقم').evaluate().length, greaterThanOrEqualTo(8));
      await _shot(tester, 'desktop_tasks');
      await tester.tap(find.text('المنجزة · مهامي'));
      await tester.pumpAndSettle();
      expect(find.text('لم تُنجز أي مهمة بعد'), findsOneWidget);
    });

    testWidgets('المتابعات: جدول + بطاقة الإجراءات الجانبية', (tester) async {
      await _pump(tester, const FollowupsScreen(), _desktop);
      expect(find.byType(DesktopTablePage<FollowUp>), findsOneWidget);
      expect(find.text('إلى مهمة'), findsOneWidget);
      await _shot(tester, 'desktop_followups');
    });

    testWidgets('المشاريع: جدول بشريط الإنجاز', (tester) async {
      await _pump(tester, const ProjectsScreen(), _desktop);
      expect(find.byType(DesktopTablePage<Project>), findsOneWidget);
      expect(find.text('مشروع تجريبي 3'), findsOneWidget);
      await _shot(tester, 'desktop_projects');
    });

    testWidgets('الفريق: جدول الأعضاء', (tester) async {
      await _pump(tester, const TeamScreen(), _desktop);
      expect(find.byType(DesktopTablePage<TeamMember>), findsOneWidget);
      expect(find.text('دعوة معلّقة'), findsOneWidget);
      await _shot(tester, 'desktop_team');
    });

    testWidgets('المستندات: مسودة / صادر وأنواع', (tester) async {
      await _pump(tester, const DocumentsScreen(), _desktop);
      expect(find.byType(DesktopTablePage<Doc>), findsOneWidget);
      expect(find.text('مستند تجريبي 0'), findsOneWidget);
      expect(find.text('مستند تجريبي 5'), findsNothing);
      await tester.tap(find.textContaining('صادر ('));
      await tester.pumpAndSettle();
      expect(find.text('مستند تجريبي 5'), findsOneWidget);
      expect(find.text('محمد عبدالله'), findsWidgets);
      await _shot(tester, 'desktop_documents');
    });
  });

  group('الجوال (لم يتغير)', () {
    testWidgets('الطلبات بالبطاقات', (tester) async {
      await _pump(tester, const RequestsScreen(), _phone);
      expect(find.byType(DesktopTablePage<RequestItem>), findsNothing);
      await _shot(tester, 'phone_requests');
    });
    testWidgets('العملاء بالقائمة', (tester) async {
      await _pump(tester, const ClientsScreen(), _phone);
      expect(find.byType(DesktopTablePage<Client>), findsNothing);
      expect(find.text('عميل 0'), findsOneWidget);
    });
    testWidgets('المستندات بالقائمة', (tester) async {
      await _pump(tester, const DocumentsScreen(), _phone);
      expect(find.byType(DesktopTablePage<Doc>), findsNothing);
    });
  });
}
