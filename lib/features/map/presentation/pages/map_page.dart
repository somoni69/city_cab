import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final Completer<GoogleMapController> _controller = Completer();

  Set<Marker> _markers = {};
  Set<Polyline> _polylines = {};
  BitmapDescriptor? _carIcon;
  late PolylinePoints _polylinePoints;

  // Добавляем переменные состояния
  bool _isSearching = false;
  String? _currentTripId;

  // Добавляем переменную выбора
  String _selectedService = 'eco'; // 'eco' или 'comfort'

  // Таймер для анимации
  Timer? _animationTimer;
  // Индекс текущей точки на маршруте
  int _polylineIndex = 0;

  // ⚠️ УБЕДИСЬ, ЧТО КЛЮЧ ВЕРНЫЙ И DIRECTIONS API ВКЛЮЧЕН В КОНСОЛИ
  final String _googleApiKey = "AIzaSyCUw6rnF4ZQOa_6Kz1O08PZQqWoU8iv4ok";

  static const CameraPosition _initialPosition = CameraPosition(
    target: LatLng(38.5598, 68.7870),
    zoom: 14.4746,
  );

  @override
  void initState() {
    super.initState();
    _polylinePoints = PolylinePoints();
    _loadCarIcon();
    // Пробуем загрузить машинки (хардкод координат центра Душанбе)
    _fetchNearbyDrivers(38.5598, 68.7870);
    // Ищем себя
    _goToMyPosition();
  }

  @override
  void dispose() {
    _animationTimer?.cancel();
    _controller.future.then((c) => c.dispose()); // По возможности
    super.dispose();
  }

  Future<void> _loadCarIcon() async {
    final Uint8List markerIcon = await getBytesFromAsset('assets/car.png', 100);
    _carIcon = BitmapDescriptor.fromBytes(markerIcon);
  }

  Future<Uint8List> getBytesFromAsset(String path, int width) async {
    ByteData data = await rootBundle.load(path);
    ui.Codec codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: width,
    );
    ui.FrameInfo fi = await codec.getNextFrame();
    return (await fi.image.toByteData(
      format: ui.ImageByteFormat.png,
    ))!.buffer.asUint8List();
  }

  // 🔥 БРОНЕБОЙНЫЙ МЕТОД ПОЛУЧЕНИЯ ПОЗИЦИИ
  Future<Position> _determinePosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return Future.error('GPS выключен. Включите его в шторке.');
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return Future.error('Разрешение на геопозицию отклонено.');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return Future.error(
        'Разрешения отклонены навсегда. Зайдите в настройки.',
      );
    }

    return await Geolocator.getCurrentPosition();
  }

  Future<void> _goToMyPosition() async {
    try {
      final position =
          await _determinePosition(); // Используем безопасный метод
      final GoogleMapController controller = await _controller.future;
      controller.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: LatLng(position.latitude, position.longitude),
            zoom: 16,
          ),
        ),
      );
      // Обновляем машинки вокруг нас
      _fetchNearbyDrivers(position.latitude, position.longitude);
    } catch (e) {
      debugPrint("Ошибка получения позиции: $e");
    }
  }

  Future<void> _fetchNearbyDrivers(double lat, double lng) async {
    try {
      // ignore: deprecated_member_use
      final List<dynamic> response = await Supabase.instance.client.rpc(
        'get_nearby_drivers',
        params: {'lat': lat, 'lng': lng, 'radius_meters': 50000.0},
      );

      final Set<Marker> newMarkers = {};
      for (var driver in response) {
        newMarkers.add(
          Marker(
            markerId: MarkerId(driver['id']),
            position: LatLng(driver['lat'], driver['lng']),
            icon: _carIcon ?? BitmapDescriptor.defaultMarker,
            rotation: 0,
            infoWindow: const InfoWindow(title: "Uber Driver"),
          ),
        );
      }

      // Не забываем добавить маркер назначения, если он есть
      if (_markers.any((m) => m.markerId.value == 'destination')) {
        newMarkers.add(
          _markers.firstWhere((m) => m.markerId.value == 'destination'),
        );
      }

      if (mounted) setState(() => _markers = newMarkers);
    } catch (e) {
      debugPrint("Ошибка загрузки водителей: $e");
    }
  }

  // 🔥 ПОСТРОЕНИЕ МАРШРУТА
  Future<void> _createRoute(LatLng destination) async {
    try {
      final position = await _determinePosition(); // Безопасно получаем старт
      final start = PointLatLng(position.latitude, position.longitude);
      final end = PointLatLng(destination.latitude, destination.longitude);

      debugPrint(
        "🗺️ Строим маршрут: ${start.latitude},${start.longitude} -> ${end.latitude},${end.longitude}",
      );

      PolylineResult result = await _polylinePoints.getRouteBetweenCoordinates(
        googleApiKey: _googleApiKey,
        request: PolylineRequest(
          origin: start,
          destination: end,
          mode: TravelMode.driving,
        ),
      );

      if (result.points.isNotEmpty) {
        debugPrint("✅ Маршрут найден! Точек: ${result.points.length}");
        List<LatLng> polylineCoordinates = result.points
            .map((point) => LatLng(point.latitude, point.longitude))
            .toList();

        setState(() {
          _polylines.add(
            Polyline(
              polylineId: const PolylineId("route"),
              color: Colors.blue,
              points: polylineCoordinates,
              width: 5,
            ),
          );
        });
      } else {
        // ЕСЛИ МАРШРУТ НЕ СТРОИТСЯ - СМОТРИ СЮДА В КОНСОЛЬ
        debugPrint("❌ Ошибка Directions API: ${result.errorMessage}");
      }
    } catch (e) {
      debugPrint("❌ Критическая ошибка маршрута: $e");
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Ошибка: $e")));
    }
  }

  // 🔥 МЕТОД ПОКАЗА ПАНЕЛИ ЗАКАЗА
  void _showOrderPanel(double distanceKm) {
    final int priceEco = (5 + distanceKm * 3).round();
    final int priceComfort = (10 + distanceKm * 4).round();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        // 🔥 ВАЖНО: StatefulBuilder позволяет обновлять виджеты внутри шторки
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 10,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 50,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  Text(
                    "Куда едем?",
                    style: TextStyle(color: Colors.grey[600], fontSize: 14),
                  ),
                  const Text(
                    "Выбрана точка на карте",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 20),

                  Text(
                    "Дистанция: ${distanceKm.toStringAsFixed(1)} км",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),

                  // 🚕 ВАРИАНТ ЭКОНОМ (Кликабельный)
                  GestureDetector(
                    onTap: () {
                      setModalState(() {
                        _selectedService = 'eco'; // Меняем выбор
                      });
                    },
                    child: _buildTaxiOption(
                      "Эконом",
                      "assets/car.png",
                      "$priceEco с.",
                      _selectedService == 'eco', // Проверяем, выбран ли он
                    ),
                  ),

                  // 🚕 ВАРИАНТ КОМФОРТ (Кликабельный)
                  GestureDetector(
                    onTap: () {
                      setModalState(() {
                        _selectedService = 'comfort'; // Меняем выбор
                      });
                    },
                    child: _buildTaxiOption(
                      "Комфорт",
                      "assets/car.png",
                      "$priceComfort с.",
                      _selectedService == 'comfort', // Проверяем, выбран ли он
                    ),
                  ),

                  const SizedBox(height: 20),

                  // КНОПКА ЗАКАЗА
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        // Отправляем правильную цену в зависимости от выбора
                        int finalPrice = _selectedService == 'eco'
                            ? priceEco
                            : priceComfort;
                        _createTrip(finalPrice);
                      },
                      child: Text(
                        "Заказать ${_selectedService == 'eco' ? 'Эконом' : 'Комфорт'}",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // Виджет для строки тарифа
  Widget _buildTaxiOption(
    String title,
    String iconPath,
    String price,
    bool isSelected,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isSelected ? Colors.grey[100]! : Colors.white,
        border: Border.all(
          color: isSelected ? Colors.black : Colors.grey[300]!,
          width: isSelected ? 2 : 1,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Image.asset(iconPath, width: 40), // Используем ту же картинку машинки
          const SizedBox(width: 15),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text(
                "2-5 мин",
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          const Spacer(),
          Text(
            price,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  // 🔥 ПАНЕЛЬ: ВОДИТЕЛЬ ЕДЕТ
  void _showDriverArrivingPanel() {
    // Если открыта панель поиска — закрываем её
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }

    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      barrierColor: Colors.transparent, // Чтобы карту было видно
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
            boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 10)],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "Водитель в пути!",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.green,
                ),
              ),
              const SizedBox(height: 20),

              // Инфо о водителе
              Row(
                children: [
                  const CircleAvatar(
                    radius: 30,
                    backgroundImage: NetworkImage(
                      'https://i.pravatar.cc/150?img=11',
                    ), // Фейк аватар
                  ),
                  const SizedBox(width: 15),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Алишер",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Text(
                        "Toyota Camry • 555 AA 01",
                        style: TextStyle(color: Colors.grey),
                      ),
                      Row(
                        children: const [
                          Icon(Icons.star, color: Colors.amber, size: 16),
                          Text(
                            " 4.9",
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const Spacer(),
                  // Кнопки действий
                  Column(
                    children: [
                      CircleAvatar(
                        backgroundColor: Colors.grey[200],
                        child: const Icon(Icons.phone, color: Colors.black),
                      ),
                      const SizedBox(height: 5),
                      CircleAvatar(
                        backgroundColor: Colors.grey[200],
                        child: const Icon(Icons.message, color: Colors.black),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const LinearProgressIndicator(
                value: 0.7,
                color: Colors.green,
                backgroundColor: Colors.grey,
              ),
              const SizedBox(height: 10),
              const Text(
                "Прибудет через 4 мин",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),

              // КНОПКА ЗАПУСКА АНИМАЦИИ
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green, // Зеленый свет
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    _startRideSimulation(); // <--- ПОЕХАЛИ!
                  },
                  icon: const Icon(Icons.play_arrow),
                  label: const Text("Начать поездку (Симуляция)"),
                ),
              ),

              const SizedBox(height: 10),

              // КНОПКА ДЛЯ ДЕМОНСТРАЦИИ
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(context); // Закрываем панель водителя

                    // Обновляем статус в базе (опционально)
                    if (_currentTripId != null) {
                      await Supabase.instance.client
                          .from('trips')
                          .update({'status': 'completed'})
                          .eq('id', _currentTripId!);
                    }

                    // Показываем рейтинг
                    _showRatingDialog();
                  },
                  icon: const Icon(Icons.flag, color: Colors.red),
                  label: const Text(
                    "Завершить поездку (Demo)",
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Функция Анимации (Двигатель)
  void _startRideSimulation() {
    // Берем точки нашего маршрута
    if (_polylines.isEmpty) return;
    final points = _polylines.first.points;

    _polylineIndex = 0;

    // Закрываем шторку "Водитель найден", чтобы видеть карту
    if (mounted && Navigator.canPop(context)) Navigator.pop(context);

    _animationTimer?.cancel();
    _animationTimer = Timer.periodic(const Duration(milliseconds: 10000), (
      timer,
    ) {
      if (_polylineIndex >= points.length - 1) {
        timer.cancel();
        // Приехали! Показываем диалог финиша
        _showRatingDialog();
        return;
      }

      // Берем следующую точку
      _polylineIndex++;
      final nextPoint = points[_polylineIndex];
      final prevPoint = points[_polylineIndex - 1];

      // Считаем поворот
      final bearing = _calculateBearing(prevPoint, nextPoint);

      setState(() {
        // Обновляем маркер водителя (удаляем старый, ставим новый в новой точке)
        // Для простоты будем считать, что ID водителя - это первый маркер в списке (или создадим спец ID)

        // Удалим все маркеры "машинок", оставим только нашу "активную"
        _markers.removeWhere((m) => m.markerId.value == 'driver_anim');

        _markers.add(
          Marker(
            markerId: const MarkerId('driver_anim'),
            position: nextPoint,
            icon: _carIcon ?? BitmapDescriptor.defaultMarker,
            rotation: bearing, // <-- ПОВОРОТ
            anchor: const Offset(0.5, 0.5), // Центр иконки
            zIndex: 2, // Поверх всего
          ),
        );
      });

      // Камера следит за машиной
      _controller.future.then((c) {
        c.animateCamera(CameraUpdate.newLatLng(nextPoint));
      });
    });
  }

  // Математика поворота (Bearing)
  double _calculateBearing(LatLng start, LatLng end) {
    double lat1 = start.latitude * math.pi / 180;
    double lng1 = start.longitude * math.pi / 180;
    double lat2 = end.latitude * math.pi / 180;
    double lng2 = end.longitude * math.pi / 180;

    double dLng = lng2 - lng1;
    double y = math.sin(dLng) * math.cos(lat2);
    double x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);

    double bearing = math.atan2(y, x);
    return (bearing * 180 / math.pi + 360) % 360;
  }

  // Экран "Оцените поездку"
  void _showRatingDialog() {
    showDialog(
      context: context,
      barrierDismissible: false, // Нельзя закрыть, пока не оценишь
      builder: (context) {
        return AlertDialog(
          title: const Center(child: Text("Как вам поездка?")),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 40,
                backgroundImage: NetworkImage(
                  'https://i.pravatar.cc/150?img=11',
                ),
              ),
              const SizedBox(height: 15),
              const Text(
                "Алишер",
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 5),
              const Text("Toyota Camry", style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 20),

              // Звездочки
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  return const Icon(Icons.star, color: Colors.amber, size: 32);
                }),
              ),
            ],
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                onPressed: () {
                  Navigator.pop(context); // Закрываем диалог
                  _resetApp(); // Сбрасываем карту
                },
                child: const Text(
                  "Отправить",
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // Сброс приложения
  void _resetApp() {
    setState(() {
      _polylines.clear(); // Убираем синюю линию
      _markers.removeWhere(
        (m) => m.markerId.value == 'destination',
      ); // Убираем флажок финиша
      _currentTripId = null;
      _isSearching = false;
      _selectedService = 'eco';
    });

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text("Поездка завершена! ✅")));
  }

  // Подписка на изменения заказа
  void _listenToTripUpdates(String tripId) {
    debugPrint("🎧 Подписываемся на обновления заказа: $tripId");

    Supabase.instance.client
        .from('trips')
        .stream(primaryKey: ['id'])
        .eq('id', tripId)
        .listen((List<Map<String, dynamic>> data) {
          if (data.isEmpty) return;

          final trip = data.first;
          final status = trip['status'];

          debugPrint("🔄 Статус обновился: $status");

          // Если статус изменился на 'accepted', показываем водителя
          if (status == 'accepted') {
            // Важно: проверяем mounted, так как это асинхронный стрим
            if (mounted) {
              _showDriverArrivingPanel();
            }
          }
        });
  }

  // Метод отправки заказа
  Future<void> _createTrip(int price) async {
    // 1. Закрываем шторку выбора цены
    Navigator.pop(context);

    // 2. Меняем состояние на "Поиск"
    setState(() => _isSearching = true);

    // Показываем шторку "Поиск водителя" (она не закрывается сама)
    _showSearchingPanel();

    try {
      final user = Supabase.instance.client.auth.currentUser;
      final position = await _determinePosition();

      // 3. Отправляем в Supabase
      final data = await Supabase.instance.client
          .from('trips')
          .insert({
            'customer_id': user?.id,
            'pickup_lat': position.latitude,
            'pickup_lng': position.longitude,
            'dropoff_lat': _markers
                .firstWhere((m) => m.markerId.value == 'destination')
                .position
                .latitude,
            'dropoff_lng': _markers
                .firstWhere((m) => m.markerId.value == 'destination')
                .position
                .longitude,
            'price': price,
            'status': 'pending', // Ждем водителя
          })
          .select()
          .single();

      _currentTripId = data['id'];
      debugPrint("✅ Заказ создан: $_currentTripId");

      // 🔥 1. ЗАПУСКАЕМ ПРОСЛУШКУ
      _listenToTripUpdates(_currentTripId!);

      // 🔥 2. Запускаем фейкового водителя (через 5 сек он сменит статус в базе)
      // Нам больше не нужно вызывать Navigator.pop внутри fakeDriver,
      // потому что stream сам увидит изменение и откроет новую панель!
      Future.delayed(const Duration(seconds: 5), () {
        _fakeDriverAccepts();
      });
    } catch (e) {
      debugPrint("Ошибка создания заказа: $e");
      setState(() => _isSearching = false);
      Navigator.pop(context); // Закрываем панель поиска
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Ошибка: $e")));
    }
  }

  // Новая шторка "Поиск водителя..."
  void _showSearchingPanel() {
    showModalBottomSheet(
      context: context,
      isDismissible: false, // Нельзя закрыть свайпом
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LinearProgressIndicator(), // Бегущая полоска
              const SizedBox(height: 20),
              const Text(
                "Поиск водителя...",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                "Предлагаем заказ ближайшим водителям",
                style: TextStyle(color: Colors.grey[600]),
              ),
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: () {
                  // Отмена заказа (пока просто закрываем)
                  setState(() => _isSearching = false);
                  Navigator.pop(context);
                },
                child: const Text(
                  "Отменить",
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Магия Симуляции (Fake Driver)
  Future<void> _fakeDriverAccepts() async {
    if (_currentTripId == null) return;
    debugPrint("🤖 Бот принимает заказ...");

    await Supabase.instance.client
        .from('trips')
        .update({
          'status': 'accepted',
        }) // Это изменение поймает наш Stream выше!
        .eq('id', _currentTripId!);
  }

  void _onMapTapped(LatLng destination) async {
    setState(() {
      _markers.removeWhere((m) => m.markerId.value == 'destination');
      _markers.add(
        Marker(
          markerId: const MarkerId("destination"),
          position: destination,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        ),
      );
    });

    // 1. Строим маршрут (рисуем линию)
    _createRoute(destination);

    // 2. Считаем дистанцию
    final position = await _determinePosition();
    // distanceBetween возвращает метры, делим на 1000 чтобы получить км
    double distanceInMeters = Geolocator.distanceBetween(
      position.latitude,
      position.longitude,
      destination.latitude,
      destination.longitude,
    );

    // 3. Показываем шторку цены
    if (mounted) {
      _showOrderPanel(distanceInMeters / 1000);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          GoogleMap(
            mapType: MapType.normal,
            initialCameraPosition: _initialPosition,
            markers: _markers,
            polylines: _polylines,
            onTap: _onMapTapped,
            onMapCreated: (c) => _controller.complete(c),
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
          ),
          Positioned(
            bottom: 30,
            right: 20,
            child: Column(
              children: [
                FloatingActionButton(
                  heroTag: "refresh",
                  backgroundColor: Colors.white,
                  onPressed: () async {
                    final pos = await _determinePosition();
                    _fetchNearbyDrivers(pos.latitude, pos.longitude);
                  },
                  child: const Icon(Icons.refresh, color: Colors.blue),
                ),
                const SizedBox(height: 10),
                FloatingActionButton(
                  heroTag: "locate",
                  backgroundColor: Colors.white,
                  onPressed: _goToMyPosition,
                  child: const Icon(Icons.my_location, color: Colors.black),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
