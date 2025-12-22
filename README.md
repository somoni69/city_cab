# City Cab 🚖 | Uber Clone

A fully functional Ride-Hailing application built with **Flutter** and **Supabase**, featuring real-time geolocation tracking, geospatial queries (PostGIS), and smooth route simulation.

![Flutter](https://img.shields.io/badge/Flutter-3.x-blue?style=flat&logo=flutter)
![Supabase](https://img.shields.io/badge/Backend-Supabase-green?style=flat&logo=supabase)
![Google Maps](https://img.shields.io/badge/API-Google_Maps-red?style=flat&logo=google-maps)
![PostGIS](https://img.shields.io/badge/Database-PostGIS-blueviolet)

---

## 📱 Demo & Screenshots

### 🎥 Live Simulation (Animation)
> The app simulates a real-time taxi ride with smooth car movement and bearing rotation along the route.

![App Demo](assets/demo.gif)
*(Place your GIF file in an 'assets' folder and name it 'demo.gif')*

| Driver Search | Route Building | Order Panel |
|:---:|:---:|:---:|
| ![Screenshot_20251222-150927](https://github.com/user-attachments/assets/3c63bcf4-e6a4-471c-8b32-049509aa133a) | ![Screenshot_20251222-150916](https://github.com/user-attachments/assets/8fab8658-2eab-4056-bbfb-556e05148580) | ![Screenshot_20251222-151123](https://github.com/user-attachments/assets/b7a444ee-38df-4a05-85ed-19f5bf70b6b7) |

---

## ✨ Key Features

* **📍 Real-time Geolocation:** User tracking and map interaction using Google Maps SDK.
* **🌍 Spatial Database (PostGIS):** Finding nearby drivers within a specific radius (e.g., 5km) using highly optimized SQL queries directly on the database level.
* **🛣️ Route Calculation:** Drawing polylines and calculating distance/ETA using Google Directions API.
* **🔄 Real-time State Management:** Listening to order status changes (`pending` -> `accepted` -> `arriving`) via Supabase Realtime streams.
* **🚕 Smooth Animation:** Custom algorithm to interpolate car movement between polyline points and calculate rotation angle (bearing) for realistic driving simulation.
* **🏗️ Clean Architecture:** Separation of concerns (Data, Domain, Presentation layers) with Dependency Injection (`GetIt`).

---

## 🛠 Tech Stack

* **Framework:** Flutter (Dart)
* **Backend:** Supabase (PostgreSQL)
* **Database Extensions:** PostGIS (for Geography/Geometry types)
* **Maps:** `Maps_flutter`
* **Location:** `geolocator`, `permission_handler`
* **Routing:** `flutter_polyline_points`
* **State Management:** Provider / BLoC (Specify what you used)
* **DI:** GetIt

---

## ⚙️ Database Setup (The Magic)

This project relies on **PostgreSQL** and **PostGIS** for location logic.

### 1. Enable PostGIS
```sql
create extension if not exists postgis with schema extensions;
