import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import 'bvr_model.dart';

class BVRService {
  static const String _key = 'bvr_entries';

  // Load all entries and sort by date descending
  Future<List<BVR>> loadEntries() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String>? jsonList = prefs.getStringList(_key);
    
    if (jsonList == null) return [];

    List<BVR> entries = jsonList.map((jsonStr) => BVR.fromJson(jsonStr)).toList();
    entries.sort((a, b) => b.date.compareTo(a.date)); // Newest first
    return entries;
  }

  // Save all entries
  Future<void> saveEntries(List<BVR> entries) async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> jsonList = entries.map((bvr) => bvr.toJson()).toList();
    await prefs.setStringList(_key, jsonList);
  }

  // Add a new entry
  Future<void> addEntry(BVR entry) async {
    final entries = await loadEntries();
    entries.add(entry);
    await saveEntries(entries);
  }

  // Delete an entry
  Future<void> deleteEntry(String id) async {
    final entries = await loadEntries();
    entries.removeWhere((e) => e.id == id);
    await saveEntries(entries);
  }

  // Get current location (requests permission if needed)
  Future<String?> getCurrentLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return null;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return null;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      return null;
    }

    try {
      Position position = await Geolocator.getCurrentPosition();
      return '${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}';
    } catch (e) {
      return null;
    }
  }

  // Create recordings directory if it doesn't exist
  Future<String> getRecordingsPath() async {
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/recordings';
    final folder = Directory(path);
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    return path;
  }
}
