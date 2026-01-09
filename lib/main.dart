import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'inspection_model.dart';
import 'db_helper.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Property Inspection',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const AuthCheck(),
    );
  }
}

/// LOGIN CHECK
class AuthCheck extends StatefulWidget {
  const AuthCheck({super.key});
  @override
  State<AuthCheck> createState() => _AuthCheckState();
}

class _AuthCheckState extends State<AuthCheck> {
  bool _loading = true;
  bool _loggedIn = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _loggedIn = prefs.getBool('isLoggedIn') ?? false;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return _loggedIn ? const HomeScreen() : const LoginScreen();
  }
}

/// LOGIN SCREEN
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _username = TextEditingController();

  Future<void> _login() async {
    if (_username.text.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Enter a username')));
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isLoggedIn', true);
    await prefs.setString('username', _username.text);

    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Login')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(
              controller: _username,
              decoration: const InputDecoration(
                  labelText: 'Username', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 20),
            ElevatedButton(onPressed: _login, child: const Text('Login')),
          ],
        ),
      ),
    );
  }
}

/// HOME SCREEN
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Inspection>> _future;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(() {
      _future = DatabaseHelper.instance.readAllInspections();
    });
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inspections'),
        actions: [
          IconButton(icon: const Icon(Icons.logout), onPressed: _logout),
        ],
      ),
      body: FutureBuilder<List<Inspection>>(
        future: _future,
        builder: (_, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snap.data!;
          if (data.isEmpty) {
            return const Center(child: Text('No inspections found. Add one!'));
          }
          return ListView.builder(
            itemCount: data.length,
            itemBuilder: (_, i) {
              final x = data[i];
              return Card(
                margin: const EdgeInsets.all(8),
                child: ListTile(
                  leading: x.photos.isNotEmpty
                      ? Image.file(File(x.photos.first),
                          width: 50, height: 50, fit: BoxFit.cover)
                      : const Icon(Icons.image_not_supported),
                  title: Text(x.propertyName),
                  subtitle: Text(x.dateCreated),
                  trailing: const Icon(Icons.arrow_forward_ios),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => InspectionDetailScreen(inspection: x),
                      ),
                    );
                    _refresh();
                  },
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        child: const Icon(Icons.add),
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AddEditInspectionScreen()),
          );
          _refresh();
        },
      ),
    );
  }
}

/// ADD/EDIT
class AddEditInspectionScreen extends StatefulWidget {
  final Inspection? inspection;
  const AddEditInspectionScreen({super.key, this.inspection});

  @override
  State<AddEditInspectionScreen> createState() =>
      _AddEditInspectionScreenState();
}

class _AddEditInspectionScreenState extends State<AddEditInspectionScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _p = TextEditingController();
  final TextEditingController _d = TextEditingController();
  String _rating = 'Good';
  List<String> _photos = [];
  double? _lat, _lng;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    final x = widget.inspection;
    if (x != null) {
      _p.text = x.propertyName;
      _d.text = x.description;
      _rating = x.rating;
      _photos = List.from(x.photos);
      _lat = x.latitude;
      _lng = x.longitude;
    }
  }

  Future<void> _pick() async {
    final XFile? pic = await _picker.pickImage(source: ImageSource.camera);
    if (pic != null) setState(() => _photos.add(pic.path));
  }

  Future<bool> _fetchLocation() async {
    bool enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enable location first')),
      );
      return false;
    }

    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever ||
        perm == LocationPermission.denied) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location permission denied')),
      );
      return false;
    }

    final pos = await Geolocator.getCurrentPosition();
    setState(() {
      _lat = pos.latitude;
      _lng = pos.longitude;
    });
    return true;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    if (_photos.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Take at least 3 photos')),
      );
      return;
    }

    // FETCH LOCATION ONLY IF NEEDED
    if (_lat == null || _lng == null) {
      final ok = await _fetchLocation();
      if (!ok) return;
    }

    final x = Inspection(
      id: widget.inspection?.id,
      propertyName: _p.text,
      description: _d.text,
      rating: _rating,
      latitude: _lat!,
      longitude: _lng!,
      dateCreated: DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),
      photos: _photos,
    );

    if (widget.inspection == null) {
      await DatabaseHelper.instance.create(x);
    } else {
      await DatabaseHelper.instance.update(x);
    }

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.inspection == null
              ? 'New Inspection'
              : 'Edit Inspection')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextFormField(
              controller: _p,
              decoration: const InputDecoration(labelText: 'Property Name'),
              validator: (v) =>
                  v!.isEmpty ? 'Enter property name' : null,
            ),
            TextFormField(
              controller: _d,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            DropdownButtonFormField(
              value: _rating,
              decoration: const InputDecoration(labelText: 'Rating'),
              items: ['Excellent', 'Good', 'Fair', 'Poor']
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (v) => setState(() => _rating = v!),
            ),
            const SizedBox(height: 20),
            const Text('Photos (Min 3):'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                ..._photos.map((p) => Stack(children: [
                      Image.file(File(p),
                          width: 100, height: 100, fit: BoxFit.cover),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _photos.remove(p);
                          }),
                          child: const Icon(Icons.remove_circle,
                              color: Colors.red),
                        ),
                      ),
                    ])),
                GestureDetector(
                  onTap: _pick,
                  child: Container(
                    width: 100,
                    height: 100,
                    color: Colors.grey[300],
                    child: const Icon(Icons.camera_alt),
                  ),
                )
              ],
            ),
            const SizedBox(height: 20),
            ElevatedButton(
                onPressed: _save,
                child: const Text('Save Inspection'),
                style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48)))
          ]),
        ),
      ),
    );
  }
}

/// DETAIL
class InspectionDetailScreen extends StatelessWidget {
  final Inspection inspection;
  const InspectionDetailScreen({super.key, required this.inspection});

  Future<void> _map() async {
    final url = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${inspection.latitude},${inspection.longitude}');
    await launchUrl(url);
  }

  Future<void> _delete(BuildContext context) async {
    await DatabaseHelper.instance.delete(inspection.id!);
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Inspection Details')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(inspection.propertyName,
              style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text('Date: ${inspection.dateCreated}'),
          Text('Rating: ${inspection.rating}'),
          const SizedBox(height: 16),
          const Text('Description:', style: TextStyle(fontWeight: FontWeight.bold)),
          Text(inspection.description),
          const SizedBox(height: 16),
          const Text('Location:', style: TextStyle(fontWeight: FontWeight.bold)),
          Text('Lat: ${inspection.latitude}, Lng: ${inspection.longitude}'),
          ElevatedButton.icon(onPressed: _map, icon: const Icon(Icons.map), label: const Text('Show Location')),
          const SizedBox(height: 16),
          const Text('Photos:', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: inspection.photos.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, crossAxisSpacing: 4, mainAxisSpacing: 4),
            itemBuilder: (_, i) => Image.file(File(inspection.photos[i]), fit: BoxFit.cover),
          ),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            ElevatedButton(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => AddEditInspectionScreen(inspection: inspection)),
                );
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Update Record'),
            ),
            ElevatedButton(
              onPressed: () => _delete(context),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Delete Record', style: TextStyle(color: Colors.white)),
            ),
          ]),
        ]),
      ),
    );
  }
}
