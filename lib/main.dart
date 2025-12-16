import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'features/map/presentation/pages/map_page.dart'; // Скоро создадим

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Инициализация Supabase (Вставь свои ключи!)
  await Supabase.initialize(
    url: 'https://dlmyamhxmsbiprekeyka.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImRsbXlhbWh4bXNiaXByZWtleWthIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjU3ODg4MTQsImV4cCI6MjA4MTM2NDgxNH0.0lZL9-_S_VeS6_FUhCf30pR5pABvP0sVbl1XNt4JqII',
  );

  if (Supabase.instance.client.auth.currentUser == null) {
    await Supabase.instance.client.auth.signInAnonymously();
  }

  try {
    // Проверяем, не вошли ли мы уже
    final session = Supabase.instance.client.auth.currentSession;
    
    if (session == null) {
      print("🚀 Пытаемся войти анонимно...");
      await Supabase.instance.client.auth.signInAnonymously();
      print("✅ Успешный вход!");
    } else {
      print("ℹ️ Пользователь уже авторизован: ${session.user.id}");
    }
  } catch (e) {
    // Если ошибка - выводим в консоль, но НЕ КРАШИМ приложение
    print("❌ Ошибка авторизации: $e");
    print("⚠️ Приложение запустится, но заказы могут не работать.");
  }

  runApp(const CityCabApp());
}

class CityCabApp extends StatelessWidget {
  const CityCabApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'City Cab',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.black),
        useMaterial3: true,
      ),
      home: const MapPage(),
    );
  }
}