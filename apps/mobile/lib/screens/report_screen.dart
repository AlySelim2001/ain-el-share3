import 'package:flutter/material.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img_lib;
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:ain_el_share3_mobile/config/dar_el_salam.dart';
import 'package:ain_el_share3_mobile/models/report.dart';
import 'package:ain_el_share3_mobile/services/offline_queue.dart';

/// Lightweight report screen for offline first reporting.
/// Selects sector, category, enters description, optional landmark/photo,
/// and saves to the offline outbox via OfflineQueueService.
/// Supports [initialService] to pre-select a service code from home card taps.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, this.initialService});

  final ServiceCode? initialService;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late final OfflineQueueService _queue;
  ServiceCode? _selectedService;
  final TextEditingController _descriptionController = TextEditingController();
  // Currently selected sector (or null if "all" / not yet selected)
  String? _selectedSector;
  LatLng? _selectedLatLng;
  XFile? _selectedImage;
  bool _exifStripped = false;
  String? _localImagePath;
  // Path of a stripped image already persisted in the offline outbox — never delete it locally.
  String? _enqueuedImagePath;

  /// Guard against rapid double-taps enqueueing duplicate reports.
  bool _isSaving = false;
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _queue = OfflineQueueService();
    // Pre-select service from home card if provided
    if (widget.initialService != null) {
      _selectedService = widget.initialService;
    }
  }

  // sectors variable removed: used only in build, inlined directly

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 800,
      maxHeight: 800,
    );
    if (picked != null) {
      final previousLocalPath = _localImagePath;
      final strippedPath = await _stripExifLocally(picked);
      // Replace flow: clean up the old stripped temp file only after the new one is ready.
      await _clearStrippedImage(previousLocalPath);
      if (!mounted) return;
      setState(() {
        _selectedImage = picked;
        _localImagePath = strippedPath;
        _exifStripped = strippedPath != picked.path;
      });
    }
  }

  /// Moves EXIF stripping off the main isolate via [compute], using JPEG encoding
  /// (quality 85) to keep file sizes small for 3G uploads and avoid UI jank (~300-900ms freeze).
  @pragma('vm:entry-point')
  static String _stripWorker(String imagePath) {
    final file = File(imagePath);
    final bytes = file.readAsBytesSync();
    final decoded = img_lib.decodeImage(bytes);
    if (decoded != null) {
      // JPEG is ~3-5x smaller than PNG for photos and still strips EXIF metadata
      final strippedBytes = img_lib.encodeJpg(decoded, quality: 85);
      final strippedPath = '${imagePath}.stripped.jpg';
      final out = File(strippedPath);
      out.writeAsBytesSync(strippedBytes);
      return strippedPath;
    }
    return imagePath;
  }

  /// Re-encodes the picked image locally using the `image` package to strip EXIF metadata.
  /// Returns the path of the re-encoded image, or the original path if re-encoding failed.
  Future<String> _stripExifLocally(XFile image) async {
    // Offload decode+encode to a background isolate to avoid UI freeze (300–900 ms on low-end)
    return await compute(_stripWorker, image.path);
  }

  Future<void> _deleteImage() async {
    // Clean up temporary stripped image file if it exists (never the original gallery/camera file).
    await _clearStrippedImage();
    if (!mounted) return;
    setState(() {
      _selectedImage = null;
      _localImagePath = null;
      _exifStripped = false;
    });
  }

  /// Deletes the on-device `.stripped.jpg` temp file when the user removes, replaces, or abandons it.
  /// Never deletes the original gallery/camera XFile, and never deletes a file already enqueued
  /// for offline sync (OfflineQueueService still needs [path] to upload it later).
  Future<void> _clearStrippedImage([String? path]) async {
    final target = path ?? _localImagePath;
    if (target == null || !target.endsWith('.stripped.jpg')) return;
    if (target == _enqueuedImagePath)
      return; // referenced by outbox row awaiting upload
    try {
      final f = File(target);
      if (await f.exists()) await f.delete();
    } catch (_) {/* best-effort; don't block UI */}
  }

  @override
  void dispose() {
    // Fire-and-forget cleanup of an un-enqueued temp file when leaving the form.
    // _clearStrippedImage skips _enqueuedImagePath, so submitted reports remain intact.
    _clearStrippedImage();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _saveReport(BuildContext context) async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    if (!mounted) return;
    setState(() => _isSaving = true);
    try {
      final report = ReportDraft.newLocal(
        tenantId: DarElSalamConfig.tenantId,
        sectorId: _selectedSector,
        serviceCode: _selectedService,
        description: _descriptionController.text.trim(),
        localImagePath: _localImagePath,
        exifStripped: _exifStripped,
        lat: _selectedLatLng?.latitude,
        lng: _selectedLatLng?.longitude,
        locationSource: 'manual',
      );

      // Protect the image path BEFORE the async SQLite insert starts so dispose/replace
      // during that await can never delete the file being enqueued.
      final pendingImagePath = _localImagePath;
      _enqueuedImagePath = pendingImagePath;
      try {
        await _queue.enqueue(report);
      } catch (e) {
        // Roll back protection only if this submission is still the owner of it.
        if (_enqueuedImagePath == pendingImagePath) _enqueuedImagePath = null;
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('تعذّر الحفظ: تعذرت الكتابة المحلية'),
            backgroundColor: const Color(0xFFB91C1C),
          ),
        );
        return; // <-- do NOT show the fake "saved locally" message below
      }
      if (!mounted) return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم وضع البلاغ في طابور الإرسال تمهيداً للمزامنة'),
          ),
        );
      }
      // Return to home
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _serviceLabel(ServiceCode code) {
    switch (code) {
      case ServiceCode.electricity:
        return 'كهرباء';
      case ServiceCode.water:
        return 'مياه/صرف';
      case ServiceCode.sewage:
        return 'صرف صحي';
      case ServiceCode.gas:
        return 'غاز';
      case ServiceCode.roads:
        return 'شارع وبنية';
      default:
        return code.name;
    }
  }

  String _selectedLatLngLabel() {
    if (_selectedLatLng == null) return '';
    return 'الإحداثيات: ${_selectedLatLng!.latitude.toStringAsFixed(6)}, ${_selectedLatLng!.longitude.toStringAsFixed(6)}';
  }

  @override
  Widget build(BuildContext context) {
    final sectors = [
      'all',
      ...DarElSalamConfig.officialSectors.map((s) => s['id'] as String),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('تسجيل بلاغ جديد'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Service selection
                DropdownButtonFormField<ServiceCode>(
                  value: _selectedService,
                  decoration: const InputDecoration(
                    labelText: 'نوع المشكلة',
                    border: OutlineInputBorder(),
                  ),
                  items: ServiceCode.values.map((ServiceCode code) {
                    return DropdownMenuItem<ServiceCode>(
                      value: code,
                      child: Text(
                        _serviceLabel(code),
                        style: const TextStyle(fontSize: 16),
                      ),
                    );
                  }).toList(),
                  onChanged: (ServiceCode? newValue) {
                    setState(() => _selectedService = newValue);
                  },
                  validator: (value) =>
                      value == null ? 'يجب اختيار نوع المشكلة' : null,
                ),
                const SizedBox(height: 16),

                // Sector selection
                DropdownButtonFormField<String>(
                  value: _selectedSector == 'all' ? null : _selectedSector,
                  decoration: const InputDecoration(
                    labelText: 'القطاع (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: 'all',
                      child: Text('جميع القطاعات'),
                    ),
                    ...DarElSalamConfig.officialSectors.map((s) {
                      final id = s['id'] as String;
                      final nameAr = s['name_ar'] as String;
                      return DropdownMenuItem(value: id, child: Text(nameAr));
                    }),
                  ],
                  onChanged: (String? newValue) {
                    setState(() => _selectedSector = newValue);
                  },
                  validator: (value) =>
                      value == null && _selectedSector != 'all'
                          ? 'يجب اختيار sector'
                          : null,
                ),
                const SizedBox(height: 16),

                // Description
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'وصف المشكلة',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                  textInputAction: TextInputAction.newline,
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'يجب إدخال وصف'
                      : null,
                ),
                const SizedBox(height: 16),

                // Selected location from map
                if (_selectedLatLng != null) ...[
                  const SizedBox(height: 8),
                  Card(
                    color: const Color(0xFFEFF6F2),
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.location_on,
                            color: Color(0xFF0F766E),
                            size: 20,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _selectedLatLngLabel(),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF0F766E),
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: () =>
                                Navigator.of(context).pushNamed('/map'),
                            icon: const Icon(Icons.map),
                            label: const Text('تغيير الموقع'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Map selection button
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).pushNamed('/map'),
                  icon: const Icon(Icons.map),
                  label: _selectedLatLng != null
                      ? Text(
                          'تغيير الموقع الحالي (${_selectedLatLng!.latitude.toStringAsFixed(4)}, ${_selectedLatLng!.longitude.toStringAsFixed(4)})')
                      : const Text('اختيار موقع على الخريطة'),
                ),
                const SizedBox(height: 16),

                // Image preview and capture section
                if (_localImagePath != null) ...[
                  Card(
                    color: const Color(0xFFF8F9FA),
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'الصورة المضافة',
                            style: TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          // Thumbnail preview
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(
                              File(_localImagePath!),
                              width: double.infinity,
                              height: 180,
                              fit: BoxFit.cover,
                              cacheWidth: 720,
                              filterQuality: FilterQuality.low,
                              errorBuilder: (_, __, ___) => const SizedBox(
                                height: 180,
                                child: Center(
                                    child: Icon(Icons.broken_image, size: 48)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // Delete button
                          OutlinedButton.icon(
                            onPressed: _deleteImage,
                            icon: const Icon(Icons.delete),
                            label: const Text('حذف الصورة'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                            ),
                          ),
                          // EXIF notice
                          const Padding(
                            padding: EdgeInsets.only(top: 8.0),
                            child: Text(
                              'ملاحظة: الصورة محفوظة محلياً فقط لحين الإرسال، ولا تُشارك بيانات EXIF علناً',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                  fontStyle: FontStyle.italic),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ] else ...[
                  // Button to capture/select image
                  OutlinedButton.icon(
                    onPressed: () => _showImageSourceDialog(context),
                    icon: const Icon(Icons.image),
                    label: const Text('إضافة صورة (كاميرا/معرض)'),
                  ),
                  const SizedBox(height: 16),
                ],

                // Save button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSaving
                        ? null
                        : _selectedService != null &&
                                _descriptionController.text.trim().isNotEmpty
                            ? () => _saveReport(context)
                            : null,
                    child: const Text('حفظ البلاغ في الطابور'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Show dialog to choose between camera and gallery
  void _showImageSourceDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('إضافة صورة'),
          content: SingleChildScrollView(
            child: ListBody(
              children: [
                ListTile(
                  leading: const Icon(Icons.camera_alt),
                  title: const Text('التقاط صورة جديدة'),
                  onTap: () {
                    Navigator.of(context).pop();
                    _pickImage(ImageSource.camera);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library),
                  title: const Text('اختيار من المعرض'),
                  onTap: () {
                    Navigator.of(context).pop();
                    _pickImage(ImageSource.gallery);
                  },
                ),
              ],
            ),
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        );
      },
    );
  }
}
