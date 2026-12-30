import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'models/home_model.dart';
import 'splash_screen.dart';
import 'services/log_service.dart'; // Phase 2
//import 'services/push_service.dart';   // Phase 3
import 'firebase_options.dart';
import 'theme/theme_controller.dart';
import 'theme/app_theme.dart';
import 'theme/text_scale_controller.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'services/session_manager.dart';
import 'services/api_client.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  LogService.instance.init(); // Phase 2
  ApiClient.initFcm(); // await venaam
  //await PushService.instance.init();   // Phase 3
  await availableCameras();

  await Hive.initFlutter();
  Hive.registerAdapter(HomeModelAdapter());
  await Hive.openBox<HomeModel>('homes');
  await Hive.openBox('session');

  // fresh install -> pazhaya login clear
  final session = Hive.box('session');
  if (session.isEmpty && Hive.box<HomeModel>('homes').isEmpty) {
    await FirebaseAuth.instance.signOut();
    await SessionManager.clearSession();
  }
  await session.put('installed', true);

  await ThemeController.load(); // saved Light / Dark mode
  await TextScaleController.init();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ThemeController.notifier,
      builder: (context, isDark, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            brightness: isDark ? Brightness.dark : Brightness.light,
            scaffoldBackgroundColor: AppColors.scaffoldBg,
          ),
          builder: (context, child) {
            return ValueListenableBuilder<FontSizeOption>(
              valueListenable: TextScaleController.notifier,
              builder: (context, option, _) {
                final mq = MediaQuery.of(context);
                final system = mq.textScaler.scale(1.0);
                return MediaQuery(
                  data: mq.copyWith(
                    textScaler: TextScaler.linear(
                      (system * TextScaleController.scaleOf(option))
                          .clamp(0.8, 1.6),
                    ),
                  ),
                  child: child!,
                );
              },
            );
          },
          home: SplashScreen(),
        );
      },
    );
  }
}