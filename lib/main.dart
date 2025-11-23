import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(const NearestDefibApp());
}

class NearestDefibApp extends StatelessWidget {
  const NearestDefibApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nearest Defibrillator',
      theme: ThemeData(
  useMaterial3: true,
  colorSchemeSeed: Colors.blue,        // Blue works for everyone
  brightness: Brightness.light,
),
      home: const DefibHomePage(),
    );
  }
}

class DefibHomePage extends StatefulWidget {
  const DefibHomePage({super.key});
  @override
  State<DefibHomePage> createState() => _DefibHomePageState();
}

class _DefibHomePageState extends State<DefibHomePage> {
  bool _loading = true;
  String _status = "Getting your location...";
  Map<String, dynamic>? _nearestDefib;
  double? _distance;

  @override
  void initState() {
    super.initState();
    _findNearestDefib();
  }

  Future<void> _findNearestDefib() async {
    setState(() {
      _loading = true;
      _status = "Getting your location...";
    });

    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      setState(() {
        _status = "Location services are disabled.";
        _loading = false;
      });
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        setState(() {
          _status = "Location permission denied.";
          _loading = false;
        });
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      setState(() {
        _status = "Location permission permanently denied.";
        _loading = false;
      });
      return;
    }

    Position position = await Geolocator.getCurrentPosition();

    setState(() => _status = "Fetching defibrillators...");

    final url = Uri.parse(
        'https://opendata.gov.je/api/3/action/datastore_search?resource_id=81d6234c-72d4-471a-8207-e85a555d280b&limit=1000');
    final response = await http.get(url);

    if (response.statusCode != 200) {
      setState(() {
        _status = "Failed to load data";
        _loading = false;
      });
      return;
    }

    final data = json.decode(response.body);
    final records = data['result']['records'] as List;

    if (records.isEmpty) {
      setState(() {
        _status = "No defibrillators found";
        _loading = false;
      });
      return;
    }

    final Distance distanceCalc = Distance();
    Map<String, dynamic>? nearest;
    double? minDistance;

    for (var record in records) {
      // Safely extract latitude and longitude as strings first
      final dynamic latField = record['Latitude'];
      final dynamic lngField = record['Longitude'];

      // Skip if missing or not convertible
      if (latField == null || lngField == null) continue;

      final String latString = latField.toString();
      final String lngString = lngField.toString();

      final double? lat = double.tryParse(latString);
      final double? lng = double.tryParse(lngString);
      if (lat == null || lng == null) continue;

      final defibLatLng = LatLng(lat, lng);
      final userLatLng = LatLng(position.latitude, position.longitude);
      final distance = distanceCalc.as(LengthUnit.Meter, userLatLng, defibLatLng);

      if (minDistance == null || distance < minDistance) {
        minDistance = distance;
        nearest = record;
        nearest?['_distance_m'] = distance;
      }
    }

    if (nearest != null) {
      setState(() {
        _nearestDefib = nearest;
        _distance = minDistance! / 1000;
        _loading = false;
      });
    } else {
      setState(() {
        _status = "No valid locations found";
        _loading = false;
      });
    }
  }

      void _openInMaps() async {
    if (_nearestDefib == null) return;

    final dynamic latField = _nearestDefib!['Latitude'];
    final dynamic lngField = _nearestDefib!['Longitude'];
    if (latField == null || lngField == null) return;

    final String latStr = latField.toString();
    final String lngStr = lngField.toString();
    final double? lat = double.tryParse(latStr);
    final double? lng = double.tryParse(lngStr);
    if (lat == null || lng == null) return;

    Position position = await Geolocator.getCurrentPosition();

    final googleUrl = Uri.parse(
      'https://www.google.com/maps/dir/?api=1'
      '&origin=${position.latitude},${position.longitude}'
      '&destination=$lat,$lng'
      '&travelmode=walking'
    );

    launchUrl(googleUrl, mode: LaunchMode.externalApplication);
  }

        @override
  Widget build(BuildContext context) {
    return Scaffold(
      // appBar: AppBar(
      //  title: const Text("Nearest Defibrillator"),
      //  backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      //),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: _loading
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    CircularProgressIndicator(),
                    SizedBox(height: 20),
                    Text("Getting your location...", textAlign: TextAlign.center),
                  ],
                )
              : (_nearestDefib == null
                  ? Text(_status)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.favorite_border, size: 90, color: Colors.blue),
                        const SizedBox(height: 20),
                        Text(
                          _nearestDefib!['Location Description'] ?? "Defibrillator",
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          "${_distance!.toStringAsFixed(2)} km away",
                          style: const TextStyle(fontSize: 20),
                        ),
                        if (_nearestDefib!['Address'] != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(_nearestDefib!['Address'], textAlign: TextAlign.center),
                          ),
                        const SizedBox(height: 30),
                        ElevatedButton.icon(
                          onPressed: _openInMaps,
                          icon: const Icon(Icons.directions),
                          label: const Text("Open in Maps"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                          ),
                        ),
                        const SizedBox(height: 20),
                        TextButton(
                          onPressed: _findNearestDefib,
                          child: const Text("Refresh"),
                        ),
                      ],
                    )),
        ),
      ),
    );
  }
}