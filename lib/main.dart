import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'firebase_options.dart'; // Αν το έχεις με flutterfire CLI

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await signInAnonymously();
  runApp(const MyApp());
}

Future<void> signInAnonymously() async {
  try {
    final userCredential = await FirebaseAuth.instance.signInAnonymously();
    print('Signed in anonymously with UID: ${userCredential.user?.uid}');
  } catch (e) {
    print('Anonymous sign-in failed: $e');
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ParkNow',
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: const MyHomePage(title: 'ParkNow Home Page'),
    );
  }
}

class MyHomePage extends StatelessWidget {
  const MyHomePage({super.key, required this.title});
  final String title;

  void _openSearch(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SearchParkingScreen()),
    );
  }

  void _openRegister(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const RegisterParkingScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        centerTitle: true,
        backgroundColor: Colors.blueAccent,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'Welcome to ParkNow!',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 40),
              ElevatedButton.icon(
                onPressed: () => _openSearch(context),
                icon: const Icon(Icons.search),
                label: const Text('Βρες θέση'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  textStyle: const TextStyle(fontSize: 18),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => _openRegister(context),
                icon: const Icon(Icons.add_location_alt),
                label: const Text('Καταχώρησε θέση'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  textStyle: const TextStyle(fontSize: 18),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------- Βρες θέση -------------------

class SearchParkingScreen extends StatefulWidget {
  const SearchParkingScreen({super.key});

  @override
  State<SearchParkingScreen> createState() => _SearchParkingScreenState();
}

class _SearchParkingScreenState extends State<SearchParkingScreen> {
  late GoogleMapController mapController;
  final Set<Marker> _markers = {};
  Timer? _refreshTimer;

  static const CameraPosition _initialCameraPosition = CameraPosition(
    target: LatLng(37.9838, 23.7275), // Αθήνα αρχικά
    zoom: 12,
  );

  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadMarkers();

    // 🔁 Αυτόματο refresh κάθε 5 λεπτά
    _refreshTimer = Timer.periodic(const Duration(minutes: 5), (timer) {
      _loadMarkers();
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadMarkers() async {
    setState(() {
      _loading = true;
    });

    try {
      final snapshot =
          await FirebaseFirestore.instance.collection('positions').get();

      final now = DateTime.now();
      const expirationDuration = Duration(hours: 24);

      final validMarkers = <Marker>[];

      for (var doc in snapshot.docs) {
      final data = doc.data();

final lat = (data['latitude'] as num?)?.toDouble();
final lng = (data['longitude'] as num?)?.toDouble();
final timestampString = data['timestamp'] as String?;

        if (lat == null || lng == null || timestampString == null) continue;

        final timestamp = DateTime.tryParse(timestampString);
        if (timestamp == null) continue;

        // 🕓 Αν έχουν περάσει > 24 ώρες → διαγραφή
        if (now.difference(timestamp) > expirationDuration) {
          await FirebaseFirestore.instance
              .collection('positions')
              .doc(doc.id)
              .delete();
          continue;
        }

        // Υπολογισμός ηλικίας
        final duration = now.difference(timestamp);
        String timeAgoText;
        Color markerColor;

        if (duration.inMinutes < 1) {
          timeAgoText = "Μόλις τώρα";
        } else if (duration.inHours < 1) {
          timeAgoText = "Πριν ${duration.inMinutes} λεπτά";
        } else {
          timeAgoText = "Πριν ${duration.inHours} ώρες";
        }

        if (duration.inMinutes < 30) {
          markerColor = Colors.green;
        } else if (duration.inHours < 3) {
          markerColor = Colors.orange;
        } else {
          markerColor = Colors.red;
        }

        validMarkers.add(
          Marker(
            markerId: MarkerId(doc.id),
            position: LatLng(lat, lng),
            infoWindow: InfoWindow(
              title: 'Θέση Παρκινγκ',
              snippet: timeAgoText,
            ),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              _colorToHue(markerColor),
            ),
          ),
        );
      }

      setState(() {
        _markers
          ..clear()
          ..addAll(validMarkers);
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _loading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Σφάλμα φόρτωσης θέσεων: $e')),
      );
    }
  }

  double _colorToHue(Color color) {
    if (color == Colors.green) return BitmapDescriptor.hueGreen;
    if (color == Colors.orange) return BitmapDescriptor.hueOrange;
    if (color == Colors.red) return BitmapDescriptor.hueRed;
    return BitmapDescriptor.hueBlue;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Βρες Θέση'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : GoogleMap(
              initialCameraPosition: _initialCameraPosition,
              markers: _markers,
              onMapCreated: (controller) {
                mapController = controller;
              },
            ),
    );
  }
}

// ------------------- Καταχώρηση Θέσης -------------------

class RegisterParkingScreen extends StatefulWidget {
  const RegisterParkingScreen({super.key});

  @override
  State<RegisterParkingScreen> createState() => _RegisterParkingScreenState();
}

class _RegisterParkingScreenState extends State<RegisterParkingScreen> {
  late GoogleMapController _mapController;
  Position? _currentPosition;
  Marker? _selectedMarker;
  String _status = "";

  static const CameraPosition _defaultPosition = CameraPosition(
    target: LatLng(37.9838, 23.7275), // Αθήνα αρχικά
    zoom: 14,
  );

  @override
  void initState() {
    super.initState();
    _determinePosition();
  }

  Future<void> _determinePosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      setState(() {
        _status = "Η τοποθεσία δεν είναι ενεργοποιημένη.";
      });
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        setState(() {
          _status = "Δεν δόθηκε άδεια τοποθεσίας.";
        });
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      setState(() {
        _status = "Η άδεια τοποθεσίας είναι μόνιμα απενεργοποιημένη.";
      });
      return;
    }

    final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high);

    setState(() {
      _currentPosition = pos;
      _selectedMarker = Marker(
        markerId: const MarkerId('selected'),
        position: LatLng(pos.latitude, pos.longitude),
        infoWindow: const InfoWindow(title: 'Επιλεγμένη Θέση'),
        draggable: true,
        onDragEnd: (newPos) {
          setState(() {
            _selectedMarker = _selectedMarker!.copyWith(positionParam: newPos);
          });
        },
      );
    });

    _mapController.animateCamera(CameraUpdate.newLatLngZoom(
        LatLng(pos.latitude, pos.longitude), 16));
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
  }

  void _onTap(LatLng pos) {
    setState(() {
      _selectedMarker = Marker(
        markerId: const MarkerId('selected'),
        position: pos,
        infoWindow: const InfoWindow(title: 'Επιλεγμένη Θέση'),
        draggable: true,
        onDragEnd: (newPos) {
          setState(() {
            _selectedMarker = _selectedMarker!.copyWith(positionParam: newPos);
          });
        },
      );
    });
  }

  Future<void> _savePosition() async {
    if (_selectedMarker == null) {
      setState(() {
        _status = "Παρακαλώ επιλέξτε μια θέση πατώντας στον χάρτη.";
      });
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        _status = "❌ Ο χρήστης δεν είναι συνδεδεμένος.";
      });
      return;
    }

    try {
      await FirebaseFirestore.instance.collection('positions').add({
        'latitude': _selectedMarker!.position.latitude,
        'longitude': _selectedMarker!.position.longitude,
        'timestamp': DateTime.now().toIso8601String(),
        'userId': user.uid,
      });

      setState(() {
        _status = "✅ Η θέση αποθηκεύτηκε επιτυχώς!";
      });
    } catch (e) {
      setState(() {
        _status = "❌ Σφάλμα αποθήκευσης: $e";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Καταχώρηση Θέσης'),
      ),
      body: Column(
        children: [
          Expanded(
            child: GoogleMap(
              initialCameraPosition: _defaultPosition,
              onMapCreated: _onMapCreated,
              markers: _selectedMarker != null ? {_selectedMarker!} : {},
              myLocationEnabled: true,
              myLocationButtonEnabled: true,
              onTap: _onTap,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              children: [
                ElevatedButton(
                  onPressed: _savePosition,
                  child: const Text('Αποθήκευση Θέσης'),
                ),
                const SizedBox(height: 10),
                Text(
                  _status,
                  style: const TextStyle(fontSize: 16),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
