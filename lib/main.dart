import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'data/notification_service.dart';
import 'supabase_config.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!SupabaseConfig.isConfigured) {
    runApp(const SetupNeededApp());
    return;
  }

  await Supabase.initialize(
    url: SupabaseConfig.supabaseUrl,
    // في النسخ الجديدة من supabase_flutter الاسم بقى publishableKey
    // (نفس المفتاح القديم اللي اسمه anon key).
    publishableKey: SupabaseConfig.supabaseAnonKey,
  );

  // إشعارات الرسايل: القناة والإذن (أندرويد 13+) قبل ما الواجهة تبدأ.
  await NotificationService.instance.init();

  runApp(const MessengerApp());
}

/// شاشة بتظهر لو بيانات Supabase لسه مكانها فاضي.
/// أحسن من كراش غامض في وشه.
class SetupNeededApp extends StatelessWidget {
  const SetupNeededApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Icon(Icons.settings_suggest, size: 56, color: AppTheme.seed),
                  SizedBox(height: 18),
                  Text(
                    'محتاج بيانات Supabase الأول',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'افتح الملف lib/supabase_config.dart وحط فيه:\n'
                    'supabaseUrl و supabaseAnonKey\n'
                    'من Project Settings → API في لوحة Supabase.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, height: 1.7),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
