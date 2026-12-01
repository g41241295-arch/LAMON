import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamon/constants/consultation_constants.dart';
import 'package:lamon/constants/consultation_theme.dart';
import 'package:lamon/models/consultation_model.dart';
import 'package:lamon/models/doctor_model.dart';
import 'package:lamon/models/reflux_prediction_model.dart';
import 'package:lamon/providers/app_state.dart';
import 'package:lamon/routes/app_routes.dart';
import 'package:lamon/screens/konsultasi/payment_success_screen.dart';
import 'package:lamon/screens/konsultasi/widgets/doctor_card.dart';
import 'package:lamon/screens/konsultasi/widgets/payment_method_item.dart';
import 'package:lamon/screens/prediction/disease_prediction_intro_screen.dart';
import 'package:lamon/screens/prediction/disease_prediction_result_screen.dart';
import 'package:lamon/widgets/app_scaffold.dart';

void main() {
  const sampleDoctor = DoctorModel(
    id: 'doc_test_1',
    name: 'dr. Ketut Maulana Kusuma Putra, Sp.PD-KGEH',
    specialty: 'Spesialis Penyakit Dalam - Gastroenterologi',
    experienceYears: 12,
    photoUrl: '',
    price: 150000,
    operatingHours: [
      OperatingHour(start: '08.00', end: '12.00'),
      OperatingHour(start: '18.00', end: '21.00'),
    ],
    alumni: 'Universitas Indonesia',
    practiceLocation: 'RSUP Nasional Dr. Cipto Mangunkusumo',
    strNumber: 'STR-3111100422198765',
    isRecommended: true,
    ratingSum: 627,
    ratingCount: 128,
    consultationsHandled: 342,
  );

  group('Konsultasi Dokter Responsive Layout Tests (Narrow Screens)', () {
    testWidgets(
      'ConsultationHeader with 2 right icons, DoctorCard, and PaymentMethodItem have zero overflow at 320dp & 1.3x text scale',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 700),
                textScaler: TextScaler.linear(1.3),
              ),
              child: AppScaffold(
                appBar: ConsultationHeader(
                  title: 'Konsultasi Dokter',
                  isYellowPill: true,
                  rightAction: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RoundHeaderAction(
                        icon: Icons.history_rounded,
                        onTap: () {},
                      ),
                      const SizedBox(width: 8),
                      RoundHeaderAction(
                        icon: Icons.cloud_upload_outlined,
                        onTap: () {},
                      ),
                    ],
                  ),
                ),
                body: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    DoctorCard(
                      doctor: sampleDoctor,
                      isRecommended: false,
                      onTapCard: () {},
                      onTapChatButton: () {},
                      onTapJamLainnya: () {},
                    ),
                    DoctorCard(
                      doctor: sampleDoctor,
                      isRecommended: true,
                      onTapCard: () {},
                      onTapChatButton: () {},
                      onTapJamLainnya: () {},
                    ),
                    PaymentMethodItem(
                      method: ConsultationConstants.paymentMethods.first,
                      isSelected: true,
                      onTap: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Konsultasi Dokter'), findsOneWidget);
        expect(find.text('+Lainnya'), findsNWidgets(2));
      },
    );

    testWidgets(
      'PaymentSuccessScreen and non-yellow ConsultationHeader have zero overflow at 320dp & 1.25x text scale',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final now = DateTime(2026, 12, 1, 12, 0);
        final mockConsultation = ConsultationModel(
          id: 'cons_test_1',
          doctorId: sampleDoctor.id,
          doctorName: sampleDoctor.name,
          doctorSpecialty: sampleDoctor.specialty,
          scheduledTime: '18.00 - 21.00',
          sessionFee: sampleDoctor.price,
          serviceFee: 10000,
          totalFee: sampleDoctor.price + 10000,
          paymentMethod: 'bca',
          paymentMethodName: 'BCA',
          virtualAccountNumber: '8809912345',
          orderId: 'ORD-TEST-001',
          paymentStatus: PaymentStatus.paid,
          paymentDeadline: now.add(const Duration(hours: 1)),
          createdAt: now,
          patientUid: 'uid_1',
          patientName: 'Pasien Uji',
          status: 'active',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 700),
                textScaler: TextScaler.linear(1.25),
              ),
              child: PaymentSuccessScreen(
                consultationId: mockConsultation.id,
                initialConsultation: mockConsultation,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(320, 700),
                textScaler: TextScaler.linear(1.25),
              ),
              child: Scaffold(
                appBar: ConsultationHeader(
                  title: 'Detail Dokter',
                  isYellowPill: false,
                ),
                body: SizedBox.shrink(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('User Feature Back Navigation Tests', () {
    testWidgets(
      'Prediksi Penyakit: Form Step 1 back returns directly to Beranda (skipping Intro)',
      (WidgetTester tester) async {
        final appState = AppState();

        await tester.pumpWidget(
          AppStateScope(
            notifier: appState,
            child: MaterialApp(
              initialRoute: AppRoutes.beranda,
              onGenerateRoute: (settings) {
                if (settings.name == AppRoutes.beranda) {
                  return MaterialPageRoute(
                    settings: settings,
                    builder: (ctx) => Scaffold(
                      body: Center(
                        child: ElevatedButton(
                          onPressed: () => Navigator.pushNamed(
                            ctx,
                            AppRoutes.diseasePrediction,
                          ),
                          child: const Text('BERANDA_ROOT'),
                        ),
                      ),
                    ),
                  );
                }
                return AppRoutes.onGenerateRoute(settings);
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Beranda -> Intro
        await tester.tap(find.text('BERANDA_ROOT'));
        await tester.pumpAndSettle();
        expect(find.byType(DiseasePredictionIntroScreen), findsOneWidget);

        // Intro -> Mulai Pemeriksaan (replaces Intro with Form Step 1)
        await tester.tap(find.text('Mulai Pemeriksaan'));
        await tester.pumpAndSettle();
        expect(find.text('Langkah 1/3: Pola Makan Sehari-hari'), findsOneWidget);

        // Step 1 -> Lanjut ke Step 2
        await tester.tap(find.text('Lanjut ke Langkah Selanjutnya'));
        await tester.pumpAndSettle();
        expect(
          find.text('Langkah 2/3: Identifikasi Makanan Berisiko'),
          findsOneWidget,
        );

        // Step 2 -> Back -> kembali ke Step 1 (bisa ubah jawaban)
        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Langkah 1/3: Pola Makan Sehari-hari'), findsOneWidget);

        // Step 1 -> Back -> langsung ke Beranda (tidak balik ke Intro!)
        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pumpAndSettle();
        expect(find.text('BERANDA_ROOT'), findsOneWidget);
      },
    );

    testWidgets(
      'Prediksi Penyakit: Result screen back returns directly to Beranda',
      (WidgetTester tester) async {
        final appState = AppState();
        final mockResult = RefluxPredictionResult(
          id: 'pred_nav_test',
          riskPercentage: 30.0,
          riskCategory: 'Risiko Rendah',
          categoryDescription: 'Aman',
          topFactors: const [],
          recommendations: const ['Pertahankan pola makan sehat'],
          dietInput: const UserDietInput(),
          createdAt: DateTime(2026, 12, 1, 12, 0),
        );

        await tester.pumpWidget(
          AppStateScope(
            notifier: appState,
            child: MaterialApp(
              initialRoute: AppRoutes.beranda,
              onGenerateRoute: (settings) {
                if (settings.name == AppRoutes.beranda) {
                  return MaterialPageRoute(
                    settings: settings,
                    builder: (ctx) => Scaffold(
                      body: Center(
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.pushNamed(
                              ctx,
                              AppRoutes.diseasePrediction,
                            );
                          },
                          child: const Text('BERANDA_ROOT'),
                        ),
                      ),
                    ),
                  );
                }
                return AppRoutes.onGenerateRoute(settings);
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Beranda -> Intro -> Result (simulating nested routes)
        await tester.tap(find.text('BERANDA_ROOT'));
        await tester.pumpAndSettle();
        final introCtx = tester.element(find.byType(DiseasePredictionIntroScreen));
        Navigator.pushNamed(
          introCtx,
          AppRoutes.diseasePredictionResult,
          arguments: {'result': mockResult},
        );
        await tester.pumpAndSettle();
        expect(find.byType(DiseasePredictionResultScreen), findsOneWidget);

        // Tap header back button on Result -> should go straight to Beranda!
        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pumpAndSettle();
        expect(find.text('BERANDA_ROOT'), findsOneWidget);
      },
    );

    testWidgets(
      'Konsultasi Dokter: PaymentSuccess returns directly to Beranda',
      (WidgetTester tester) async {
        final now = DateTime(2026, 12, 1, 12, 0);
        final mockConsultation = ConsultationModel(
          id: 'cons_nav_1',
          doctorId: sampleDoctor.id,
          doctorName: sampleDoctor.name,
          doctorSpecialty: sampleDoctor.specialty,
          scheduledTime: '18.00 - 21.00',
          sessionFee: sampleDoctor.price,
          serviceFee: 10000,
          totalFee: sampleDoctor.price + 10000,
          paymentMethod: 'bca',
          paymentMethodName: 'BCA',
          virtualAccountNumber: '8809912345',
          orderId: 'ORD-NAV-001',
          paymentStatus: PaymentStatus.paid,
          paymentDeadline: now.add(const Duration(hours: 1)),
          createdAt: now,
          patientUid: 'uid_1',
          patientName: 'Pasien Uji',
          status: 'active',
        );

        await tester.pumpWidget(
          MaterialApp(
            initialRoute: AppRoutes.beranda,
            onGenerateRoute: (settings) {
              if (settings.name == AppRoutes.beranda) {
                return MaterialPageRoute(
                  settings: settings,
                  builder: (ctx) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.push(
                            ctx,
                            MaterialPageRoute(
                              settings: const RouteSettings(name: '/konsultasi'),
                              builder: (listCtx) => Scaffold(
                                body: Center(
                                  child: ElevatedButton(
                                    onPressed: () => Navigator.pushNamed(
                                      listCtx,
                                      '/konsultasi/payment-success/${mockConsultation.id}',
                                      arguments: mockConsultation,
                                    ),
                                    child: const Text('OPEN_SUCCESS'),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        child: const Text('BERANDA_ROOT'),
                      ),
                    ),
                  ),
                );
              }
              return AppRoutes.onGenerateRoute(settings);
            },
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('BERANDA_ROOT'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OPEN_SUCCESS'));
        await tester.pumpAndSettle();
        expect(find.byType(PaymentSuccessScreen), findsOneWidget);

        await tester.ensureVisible(find.text('Kembali ke Beranda'));
        await tester.tap(find.text('Kembali ke Beranda'));
        await tester.pumpAndSettle();
        expect(find.text('BERANDA_ROOT'), findsOneWidget);
      },
    );
  });
}
