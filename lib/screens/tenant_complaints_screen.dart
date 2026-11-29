import '../theme/tenant_theme.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/image_compress_util.dart';
import '../widgets/fancy_toast.dart';
import '../widgets/app_shimmer.dart';
import '../widgets/keyboard_responsive_layout.dart';
import '../widgets/animated_image_upload_progress_bar.dart';

class TenantComplaintsScreen extends StatefulWidget {
  const TenantComplaintsScreen({super.key});

  @override
  State<TenantComplaintsScreen> createState() => _TenantComplaintsScreenState();
}

class _TenantComplaintsScreenState extends State<TenantComplaintsScreen> {
  bool _isLoading = true;
  List<Complaint> _complaints = [];
  String? _errorMessage;
  String _selectedFilter = 'ALL'; // 'ALL', 'PENDING', 'IN_PROGRESS', 'RESOLVED'

  final List<Map<String, dynamic>> _categories = [
    {'key': 'PLUMBING', 'label': 'Plumbing', 'icon': Icons.plumbing_rounded, 'color': Color(0xFF6B7E58)},
    {'key': 'ELECTRICAL', 'label': 'Electrical', 'icon': Icons.electric_bolt_rounded, 'color': Color(0xFFD97706)},
    {'key': 'CLEANING', 'label': 'Cleaning', 'icon': Icons.cleaning_services_rounded, 'color': Color(0xFF059669)},
    {'key': 'WIFI', 'label': 'WiFi & Net', 'icon': Icons.wifi_rounded, 'color': Color(0xFF7A8D67)},
    {'key': 'MAINTENANCE', 'label': 'Room & Furniture', 'icon': Icons.build_rounded, 'color': Color(0xFF8A9E76)},
    {'key': 'NOISE', 'label': 'Noise / Disturbance', 'icon': Icons.volume_off_rounded, 'color': Color(0xFFE3412C)},
    {'key': 'OTHER', 'label': 'Other', 'icon': Icons.help_outline_rounded, 'color': Color(0xFF64748B)},
  ];

  @override
  void initState() {
    super.initState();
    _fetchComplaints();
  }

  Future<void> _fetchComplaints() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await ApiService.fetchMyComplaints();
      if (!mounted) return;
      setState(() {
        final fiveDaysAgo = DateTime.now().subtract(const Duration(days: 5));
        _complaints = data
            .whereType<Map<String, dynamic>>()
            .map((e) => Complaint.fromJson(e))
            .where((c) => !(c.isResolved && c.resolvedAt != null && c.resolvedAt!.isBefore(fiveDaysAgo)))
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = ApiService.cleanErrorMessage(e);
      });
    }
  }

  List<Complaint> get _filteredComplaints {
    if (_selectedFilter == 'ALL') return _complaints;
    return _complaints.where((c) => c.status == _selectedFilter).toList();
  }

  void _showRaiseComplaintModal() {
    String? selectedCategory;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    Uint8List? selectedImageBytes;
    bool isImageLoading = false;
    bool isSubmitting = false;
    String? modalError;

    Future<void> pickPhoto(ImageSource source, StateSetter setModalState) async {
      try {
        final picker = ImagePicker();
        final img = await picker.pickImage(source: source, maxWidth: 1200);
        if (img == null) return;
        setModalState(() => isImageLoading = true);
        final bytes = await img.readAsBytes();
        final compressed = await ImageCompressUtil.compressDocumentOrBill(bytes);
        setModalState(() {
          selectedImageBytes = compressed;
          isImageLoading = false;
        });
      } catch (e) {
        debugPrint('[TenantComplaint] Pick image error: $e');
        setModalState(() => isImageLoading = false);
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Theme(
        data: TenantTheme.themeData,
        child: StatefulBuilder(
        builder: (context, setModalState) {
          final viewInsets = MediaQuery.of(context).viewInsets.bottom;
          final navPadding = MediaQuery.of(context).padding.bottom;
          final bottomPad = viewInsets > 0 ? (viewInsets + 20) : (20 + navPadding);

          return Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 18,
              bottom: bottomPad,
            ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: KeyboardAutoScroll(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.assignment_late_outlined, color: Color(0xFFD97706), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Raise Complaint',
                            style: GoogleFonts.lato(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            'Sent privately to admin • Not shared with other tenants',
                            style: GoogleFonts.lato(
                              fontSize: 11.5,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (modalError != null) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Text(
                      modalError!,
                      style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],

                // Category Chips
                Text(
                  'Select Issue Category (Optional)',
                  style: GoogleFonts.lato(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF334155)),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _categories.map((cat) {
                    final isSel = selectedCategory == cat['key'];
                    return GestureDetector(
                      onTap: () => setModalState(() {
                        selectedCategory = isSel ? null : cat['key'] as String;
                      }),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: isSel ? (cat['color'] as Color).withValues(alpha: 0.12) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSel ? (cat['color'] as Color) : const Color(0xFFE2E8F0),
                            width: isSel ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(cat['icon'] as IconData, size: 14, color: isSel ? (cat['color'] as Color) : const Color(0xFF64748B)),
                            const SizedBox(width: 5),
                            Text(
                              cat['label'] as String,
                              style: GoogleFonts.lato(
                                fontSize: 12,
                                fontWeight: isSel ? FontWeight.w700 : FontWeight.w600,
                                color: isSel ? (cat['color'] as Color) : const Color(0xFF475569),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                Text(
                  'Complaint Title *',
                  style: GoogleFonts.lato(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    hintText: 'e.g. Bathroom tap leaking, Fan not working',
                    hintStyle: GoogleFonts.lato(color: const Color(0xFF94A3B8), fontSize: 13),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: TenantTheme.primary, width: 1.5)),
                  ),
                ),
                const SizedBox(height: 14),

                Text(
                  'Description & Details (Optional)',
                  style: GoogleFonts.lato(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Describe the problem clearly so admin can resolve it quickly (optional)...',
                    hintStyle: GoogleFonts.lato(color: const Color(0xFF94A3B8), fontSize: 13),
                    contentPadding: const EdgeInsets.all(14),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: TenantTheme.primary, width: 1.5)),
                  ),
                ),
                const SizedBox(height: 14),

                // Media Attachment
                Text(
                  'Attach Photo Proof (Optional)',
                  style: GoogleFonts.lato(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF334155)),
                ),
                const SizedBox(height: 8),
                AnimatedImageUploadProgressBar(
                  isUploading: isImageLoading,
                  title: 'Uploading Photo Proof...',
                  subtitle: 'Optimizing and attaching to complaint...',
                  gradientColors: const [
                    Color(0xFF7A8D67),
                    Color(0xFF9CAF88),
                    Color(0xFFAEC09B),
                  ],
                ),
                if (selectedImageBytes != null) ...[
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          selectedImageBytes!,
                          height: 120,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: GestureDetector(
                          onTap: () => setModalState(() => selectedImageBytes = null),
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                            child: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 8,
                        right: 8,
                        child: GestureDetector(
                          onTap: () => pickPhoto(ImageSource.gallery, setModalState),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.change_circle_outlined, size: 14, color: Colors.white),
                                const SizedBox(width: 4),
                                Text(
                                  'Change',
                                  style: GoogleFonts.lato(fontSize: 11.5, color: Colors.white, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isImageLoading ? null : () => pickPhoto(ImageSource.camera, setModalState),
                          icon: const Icon(Icons.camera_alt_outlined, size: 18),
                          label: const Text('Take Photo'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF475569),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isImageLoading ? null : () => pickPhoto(ImageSource.gallery, setModalState),
                          icon: const Icon(Icons.photo_library_outlined, size: 18),
                          label: const Text('From Gallery'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF475569),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: (isSubmitting || isImageLoading)
                        ? null
                        : () async {
                            final title = titleCtrl.text.trim();
                            final desc = descCtrl.text.trim();

                            if (title.isEmpty) {
                              setModalState(() => modalError = 'Please provide a complaint title.');
                              return;
                            }

                            setModalState(() {
                              isSubmitting = true;
                              modalError = null;
                            });

                            try {
                              String? r2PublicUrl;
                              String? base64Str;
                              if (selectedImageBytes != null) {
                                try {
                                  final presigned = await ApiService.getPresignedUploadUrl(
                                    folder: 'complaints',
                                    fileName: 'complaint_${DateTime.now().millisecondsSinceEpoch}.webp',
                                    contentType: 'image/webp',
                                  );
                                  final uploadUrl = presigned['uploadUrl']?.toString();
                                  final publicUrl = presigned['publicUrl']?.toString();
                                  if (uploadUrl != null && publicUrl != null && !uploadUrl.contains('mock-presigned=true')) {
                                    final ok = await ApiService.uploadBytesToR2(uploadUrl, selectedImageBytes!, 'image/webp');
                                    if (ok) {
                                      r2PublicUrl = publicUrl;
                                    }
                                  }
                                } catch (err) {
                                  debugPrint('[TenantComplaints] R2 direct upload bypassed: $err');
                                }
                                if (r2PublicUrl == null) {
                                  base64Str = 'data:image/webp;base64,${base64Encode(selectedImageBytes!)}';
                                }
                              }

                              final nav = Navigator.of(ctx);
                              await ApiService.createComplaint(
                                category: selectedCategory,
                                title: title,
                                description: desc,
                                mediaUrl: r2PublicUrl,
                                mediaBase64: base64Str,
                              );
                              nav.pop();
                              if (context.mounted) {
                                FancyToast.showSuccess(
                                  context,
                                  'Complaint Raised Successfully',
                                  message: 'Admin has been notified with your room details.',
                                );
                              }
                              _fetchComplaints();
                            } catch (e) {
                              setModalState(() {
                                isSubmitting = false;
                                modalError = ApiService.cleanErrorMessage(e);
                              });
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TenantTheme.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 0,
                    ),
                    child: isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            'Submit Complaint',
                            style: GoogleFonts.lato(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        );
      },
    ),
    ),
    );
  }

  void _showMediaDialog(String mediaUrl, String title) {
    showDialog(
      context: context,
      builder: (ctx) => Theme(
        data: TenantTheme.themeData,
        child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: GoogleFonts.lato(fontWeight: FontWeight.bold, fontSize: 16),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
                    child: _buildImageFromUrl(mediaUrl, maxHeight: 400),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildImageFromUrl(String url, {double? maxHeight}) {
    if (url.startsWith('data:image')) {
      final commaIdx = url.indexOf(',');
      final b64 = commaIdx != -1 ? url.substring(commaIdx + 1) : url;
      try {
        final bytes = base64Decode(b64);
        return Image.memory(bytes, fit: BoxFit.contain, height: maxHeight);
      } catch (_) {
        return const SizedBox(height: 100, child: Center(child: Text('Invalid image format')));
      }
    }
    return Image.network(url, fit: BoxFit.contain, height: maxHeight);
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: TenantTheme.themeData,
      child: Scaffold(
        backgroundColor: TenantTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF0F172A), size: 18),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/tenant_home');
            }
          },
        ),
        title: Text(
          'My Complaints',
          style: GoogleFonts.lato(fontWeight: FontWeight.w800, fontSize: 18, color: const Color(0xFF0F172A)),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: const Color(0xFFF1F5F9), height: 1),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showRaiseComplaintModal,
        backgroundColor: TenantTheme.primary,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: Text(
          'Raise Complaint',
          style: GoogleFonts.lato(fontWeight: FontWeight.w700, color: Colors.white),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _fetchComplaints,
        color: TenantTheme.primary,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 14, 16, 96 + MediaQuery.paddingOf(context).bottom),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip('ALL', 'All (${_complaints.length})'),
                        const SizedBox(width: 8),
                        _buildFilterChip('PENDING', 'Pending (${_complaints.where((c) => c.isPending).length})'),
                        const SizedBox(width: 8),
                        _buildFilterChip('IN_PROGRESS', 'In Progress (${_complaints.where((c) => c.isInProgress).length})'),
                        const SizedBox(width: 8),
                        _buildFilterChip('RESOLVED', 'Resolved (${_complaints.where((c) => c.isResolved).length})'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (_isLoading) ...[
                    const AppShimmer(
                      child: Column(
                        children: [
                          ShimmerBox(height: 130, borderRadius: 16),
                          SizedBox(height: 12),
                          ShimmerBox(height: 130, borderRadius: 16),
                          SizedBox(height: 12),
                          ShimmerBox(height: 130, borderRadius: 16),
                        ],
                      ),
                    ),
                  ] else if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          Text(_errorMessage!, style: const TextStyle(color: Color(0xFFDC2626))),
                          const SizedBox(height: 10),
                          ElevatedButton(onPressed: _fetchComplaints, child: const Text('Retry')),
                        ],
                      ),
                    ),
                  ] else if (_filteredComplaints.isEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFF1F5F9)),
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: const BoxDecoration(color: Color(0xFFF8FAFC), shape: BoxShape.circle),
                            child: const Icon(Icons.check_circle_outline_rounded, color: Color(0xFF10B981), size: 40),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _selectedFilter == 'ALL' ? 'No Complaints Found' : 'No $_selectedFilter Complaints',
                            style: GoogleFonts.lato(fontSize: 16, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'If you face any issues with maintenance, WiFi, or room utilities, tap "Raise Complaint" below.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.lato(fontSize: 12.5, color: const Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _filteredComplaints.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final item = _filteredComplaints[index];
                        return _buildComplaintCard(item);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    final isSel = _selectedFilter == key;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSel ? TenantTheme.primary : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSel ? TenantTheme.primary : const Color(0xFFE2E8F0)),
          boxShadow: isSel
              ? [BoxShadow(color: TenantTheme.primary.withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 2))]
              : const [],
        ),
        child: Text(
          label,
          style: GoogleFonts.lato(
            fontSize: 12.5,
            fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
            color: isSel ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  Widget _buildComplaintCard(Complaint complaint) {
    final catInfo = _categories.firstWhere(
      (c) => c['key'] == complaint.category,
      orElse: () => {'label': complaint.category, 'icon': Icons.help_outline_rounded, 'color': const Color(0xFF64748B)},
    );

    Color statusColor;
    Color statusBg;
    String statusText;
    IconData statusIcon;

    if (complaint.isResolved) {
      statusColor = const Color(0xFF059669);
      statusBg = const Color(0xFFECFDF5);
      statusText = 'Resolved';
      statusIcon = Icons.check_circle_rounded;
    } else if (complaint.isInProgress) {
      statusColor = const Color(0xFF7A8D67);
      statusBg = const Color(0xFFEFF3EB);
      statusText = 'In Progress';
      statusIcon = Icons.autorenew_rounded;
    } else {
      statusColor = const Color(0xFFD97706);
      statusBg = const Color(0xFFFEF3C7);
      statusText = 'Pending Review';
      statusIcon = Icons.hourglass_empty_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF1F5F9)),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 10, offset: Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Category + Status Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (catInfo['color'] as Color).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(catInfo['icon'] as IconData, size: 13, color: catInfo['color'] as Color),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          catInfo['label'] as String,
                          style: GoogleFonts.lato(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: catInfo['color'] as Color,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 12, color: statusColor),
                    const SizedBox(width: 4),
                    Text(
                      statusText,
                      style: GoogleFonts.lato(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Title
          Text(
            complaint.title,
            style: GoogleFonts.lato(fontSize: 16, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
          ),
          const SizedBox(height: 4),

          // Date
          Text(
            DateFormat('dd MMM yyyy, hh:mm a').format(complaint.createdAt),
            style: GoogleFonts.lato(fontSize: 11.5, color: const Color(0xFF94A3B8)),
          ),
          // Description
          if (complaint.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              complaint.description,
              style: GoogleFonts.lato(fontSize: 13.5, color: const Color(0xFF475569), height: 1.4),
            ),
          ],

          // Attached Media Preview
          if (complaint.mediaUrl != null && complaint.mediaUrl!.isNotEmpty) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => _showMediaDialog(complaint.mediaUrl!, complaint.title),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  children: [
                    _buildImageFromUrl(complaint.mediaUrl!, maxHeight: 140),
                    Positioned(
                      bottom: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: const Color(0xBF000000), borderRadius: BorderRadius.circular(8)),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.zoom_in_rounded, size: 14, color: Colors.white),
                            SizedBox(width: 4),
                            Text('Tap to view', style: TextStyle(color: Colors.white, fontSize: 11)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Admin Response Bubble
          if (complaint.adminReply != null && complaint.adminReply!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: TenantTheme.primarySoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: TenantTheme.primaryBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.forum_outlined, size: 15, color: TenantTheme.primary),
                      const SizedBox(width: 6),
                      Text(
                        'Admin Response',
                        style: GoogleFonts.lato(fontSize: 12, fontWeight: FontWeight.w800, color: TenantTheme.primary),
                      ),
                      if (complaint.repliedAt != null) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              DateFormat('dd MMM, hh:mm a').format(complaint.repliedAt!),
                              style: GoogleFonts.lato(fontSize: 10.5, color: TenantTheme.primary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    complaint.adminReply!,
                    style: GoogleFonts.lato(fontSize: 13, color: TenantTheme.textPrimary, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
