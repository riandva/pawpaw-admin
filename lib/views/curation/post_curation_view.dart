import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import '../../api/admin_api.dart';
import '../../config/admin_theme.dart';
import '../../controllers/admin_dashboard_controller.dart';
import '../../models/admin_models.dart';
import '../widgets/app_notification.dart';

class PostCurationView extends StatefulWidget {
  const PostCurationView({super.key});

  @override
  State<PostCurationView> createState() => _PostCurationViewState();
}

class _PostCurationViewState extends State<PostCurationView> {
  final AdminApi _api = AdminApi();
  final TextEditingController _searchCtrl = TextEditingController();

  String _selectedType = 'adopt'; // 'adopt' | 'lost'
  String _selectedFilter = 'verify'; // 'verify' | 'paid' | 'rejected' | ''
  String _searchQuery = '';
  bool _isLoading = true;
  List<CuratedPostModel> _posts = [];

  static const List<String> _quickRejectReasons = [
    'Gambar tidak senonoh / tidak pantas',
    'Mengandung nomor telepon / kontak pribadi',
    'Mengandung kata kasar / tidak sopan',
    'Konten spam / tidak relevan',
  ];

  @override
  void initState() {
    super.initState();
    _loadPosts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPosts() async {
    setState(() => _isLoading = true);
    final filterArg = _selectedFilter.isEmpty ? null : _selectedFilter;
    final list = _selectedType == 'adopt'
        ? await _api.getAdoptPostsForCuration(filter: filterArg)
        : await _api.getLostPostsForCuration(filter: filterArg);
    if (!mounted) return;
    setState(() {
      _posts = list;
      _isLoading = false;
    });
  }

  List<CuratedPostModel> get _filteredPosts {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _posts;
    return _posts.where((p) {
      return p.name.toLowerCase().contains(q) ||
          p.desc.toLowerCase().contains(q) ||
          p.city.toLowerCase().contains(q) ||
          p.ownerName.toLowerCase().contains(q) ||
          p.petTypeName.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _refreshAll() async {
    await _loadPosts();
    if (Get.isRegistered<AdminDashboardController>()) {
      await Get.find<AdminDashboardController>().refreshPendingCurationCount();
    }
  }

  Future<void> _approvePost(CuratedPostModel post) async {
    final ok = await _api.curatePost(
      postType: post.postType,
      id: post.id,
      action: 'approve',
    );
    if (ok) {
      AppNotification.showSuccess(
        title: 'Posting Disetujui',
        message: '"${post.name.isEmpty ? 'Posting' : post.name}" kini tayang untuk pengguna.',
      );
      await _refreshAll();
    } else {
      AppNotification.showError(
        title: 'Gagal Menyetujui',
        message: 'Tidak dapat menyetujui posting saat ini.',
      );
    }
  }

  void _showRejectDialog(CuratedPostModel post) {
    final reasonCtrl = TextEditingController();
    final selectedQuick = <String>{};

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.block_rounded, color: AdminTheme.danger, size: 22),
              SizedBox(width: 10),
              Text(
                'Tolak Posting',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AdminTheme.textPrimary),
              ),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pilih alasan penolakan untuk posting "${post.name.isEmpty ? 'Tanpa Judul' : post.name}":',
                    style: const TextStyle(fontSize: 13, color: AdminTheme.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _quickRejectReasons.map((reason) {
                      final isSelected = selectedQuick.contains(reason);
                      return FilterChip(
                        label: Text(reason, style: const TextStyle(fontSize: 12)),
                        selected: isSelected,
                        selectedColor: AdminTheme.dangerLight,
                        checkmarkColor: AdminTheme.danger,
                        side: BorderSide(color: isSelected ? AdminTheme.danger : AdminTheme.border),
                        onSelected: (val) {
                          setDialogState(() {
                            if (val) {
                              selectedQuick.add(reason);
                            } else {
                              selectedQuick.remove(reason);
                            }
                            reasonCtrl.text = selectedQuick.join('; ');
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Alasan Penolakan (Detail)',
                      hintText: 'Tulis alasan spesifik untuk pengguna...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AdminTheme.danger,
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              onPressed: () async {
                final reason = reasonCtrl.text.trim().isNotEmpty
                    ? reasonCtrl.text.trim()
                    : 'Melanggar pedoman konten PawPaw';
                Navigator.of(ctx).pop();
                final ok = await _api.curatePost(
                  postType: post.postType,
                  id: post.id,
                  action: 'reject',
                  reason: reason,
                );
                if (ok) {
                  AppNotification.showWarning(
                    title: 'Posting Ditolak',
                    message: 'Posting ditolak: $reason',
                  );
                  await _refreshAll();
                } else {
                  AppNotification.showError(
                    title: 'Gagal Menolak',
                    message: 'Terjadi kesalahan saat menolak posting.',
                  );
                }
              },
              child: const Text('Tolak Posting', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(CuratedPostModel post) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Hapus Posting Permanen', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text(
          'Yakin ingin menghapus posting "${post.name.isEmpty ? 'Tanpa Judul' : post.name}" secara permanen?',
          style: const TextStyle(color: AdminTheme.textSecondary),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AdminTheme.danger,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              final ok = await _api.deleteCuratedPost(postType: post.postType, id: post.id);
              if (ok) {
                AppNotification.showSuccess(
                  title: 'Posting Dihapus',
                  message: 'Posting berhasil dihapus dari database.',
                );
                await _refreshAll();
              } else {
                AppNotification.showError(
                  title: 'Gagal Menghapus',
                  message: 'Tidak dapat menghapus posting saat ini.',
                );
              }
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  void _openImageLightbox(List<String> images, int initialIndex) {
    int currentIndex = initialIndex;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          backgroundColor: const Color(0xFF0F172A),
          insetPadding: const EdgeInsets.all(24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: SizedBox(
            width: 780,
            height: 600,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Inspeksi Foto (${currentIndex + 1} / ${images.length})',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      Row(
                        children: [
                          if (images.length > 1) ...[
                            IconButton(
                              onPressed: currentIndex > 0
                                  ? () => setModalState(() => currentIndex--)
                                  : null,
                              icon: const Icon(Icons.chevron_left_rounded, color: Colors.white),
                            ),
                            IconButton(
                              onPressed: currentIndex < images.length - 1
                                  ? () => setModalState(() => currentIndex++)
                                  : null,
                              icon: const Icon(Icons.chevron_right_rounded, color: Colors.white),
                            ),
                          ],
                          IconButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            icon: const Icon(Icons.close_rounded, color: Colors.white),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFF334155)),
                Expanded(
                  child: InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 4.0,
                    child: Center(
                      child: Image.network(
                        images[currentIndex],
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.broken_image_rounded, color: Colors.white54, size: 48),
                            SizedBox(height: 8),
                            Text('Gagal memuat gambar', style: TextStyle(color: Colors.white70)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visiblePosts = _filteredPosts;
    final dateFmt = DateFormat('dd MMM yyyy, HH:mm');

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kurasi Posting Adopsi & Lost/Found',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AdminTheme.textPrimary),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Inspeksi visual foto (anti konten tidak senonoh) serta deteksi otomatis nomor telepon & kata kasar sebelum tayang.',
                      style: TextStyle(fontSize: 13, color: AdminTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AdminTheme.brandDark,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _refreshAll,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Refresh'),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Controls: Type toggle + status chips + search bar
          Container(
            padding: const EdgeInsets.all(14),
            decoration: AdminTheme.cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: 'adopt',
                          icon: Icon(Icons.pets_rounded, size: 16),
                          label: Text('Posting Adopsi'),
                        ),
                        ButtonSegment(
                          value: 'lost',
                          icon: Icon(Icons.campaign_rounded, size: 16),
                          label: Text('Lost & Found'),
                        ),
                      ],
                      selected: {_selectedType},
                      onSelectionChanged: (val) {
                        setState(() => _selectedType = val.first);
                        _loadPosts();
                      },
                    ),
                    _buildFilterChip('verify', 'Menunggu Kurasi'),
                    _buildFilterChip('paid', 'Disetujui'),
                    _buildFilterChip('rejected', 'Ditolak'),
                    _buildFilterChip('', 'Semua'),
                    SizedBox(
                      width: 280,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (val) => setState(() => _searchQuery = val),
                        decoration: InputDecoration(
                          isDense: true,
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded, size: 16),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          hintText: 'Cari judul, deskripsi, kota, pemilik...',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Post list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AdminTheme.primary))
                : visiblePosts.isEmpty
                    ? Container(
                        width: double.infinity,
                        decoration: AdminTheme.cardDecoration(),
                        alignment: Alignment.center,
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.fact_check_outlined, size: 48, color: AdminTheme.textMuted),
                            SizedBox(height: 10),
                            Text(
                              'Tidak ada posting pada filter ini',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AdminTheme.textSecondary),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        itemCount: visiblePosts.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (context, index) => _buildPostCard(visiblePosts[index], dateFmt),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String filterKey, String label) {
    final isSelected = _selectedFilter == filterKey;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: AdminTheme.primaryLight,
      backgroundColor: AdminTheme.background,
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
        color: isSelected ? AdminTheme.brandDark : AdminTheme.textSecondary,
      ),
      side: BorderSide(color: isSelected ? AdminTheme.primary : AdminTheme.border),
      onSelected: (_) {
        setState(() => _selectedFilter = filterKey);
        _loadPosts();
      },
    );
  }

  Widget _buildPostCard(CuratedPostModel post, DateFormat dateFmt) {
    final hasFlags = post.moderationFlags.isNotEmpty;
    final categoryBadge = post.postType == 'adopt'
        ? 'ADOPSI'
        : (post.isLost == true ? 'HEWAN HILANG' : 'HEWAN DITEMUKAN');

    Color statusBg = AdminTheme.warningLight;
    Color statusFg = AdminTheme.warning;
    String statusLabel = post.status.toUpperCase();
    if (post.status == 'paid') {
      statusBg = AdminTheme.successLight;
      statusFg = AdminTheme.success;
      statusLabel = 'DISETUJUI';
    } else if (post.status == 'rejected') {
      statusBg = AdminTheme.dangerLight;
      statusFg = AdminTheme.danger;
      statusLabel = 'DITOLAK';
    } else if (post.status == 'verify') {
      statusLabel = 'MENUNGGU KURASI';
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AdminTheme.cardDecoration(
        borderColor: hasFlags ? AdminTheme.danger.withValues(alpha: 0.45) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: Badges & timestamps
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AdminTheme.primaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  categoryBadge,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AdminTheme.brandDark),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  statusLabel,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: statusFg),
                ),
              ),
              const Spacer(),
              Text(
                dateFmt.format(post.createdAt.toLocal()),
                style: const TextStyle(fontSize: 12, color: AdminTheme.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Auto-moderation warning banner
          if (hasFlags) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AdminTheme.dangerLight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AdminTheme.danger.withValues(alpha: 0.4)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.warning_amber_rounded, color: AdminTheme.danger, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Terdeteksi Pelanggaran Otomatis',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AdminTheme.danger),
                        ),
                        const SizedBox(height: 4),
                        ...post.moderationReasons.map(
                          (r) => Text(
                            '• $r',
                            style: const TextStyle(fontSize: 12.5, color: Color(0xFF991B1B)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Image strip + details
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Images column
              SizedBox(
                width: 240,
                child: post.allImages.isEmpty
                    ? Container(
                        height: 150,
                        decoration: BoxDecoration(
                          color: AdminTheme.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AdminTheme.border),
                        ),
                        alignment: Alignment.center,
                        child: const Text('Tidak ada foto', style: TextStyle(color: AdminTheme.textMuted)),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: () => _openImageLightbox(post.allImages, 0),
                            borderRadius: BorderRadius.circular(12),
                            child: Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.network(
                                    post.allImages.first,
                                    width: 240,
                                    height: 150,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      width: 240,
                                      height: 150,
                                      color: AdminTheme.background,
                                      alignment: Alignment.center,
                                      child: const Icon(Icons.broken_image_rounded, color: AdminTheme.textMuted),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 8,
                                  bottom: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.65),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.zoom_in_rounded, color: Colors.white, size: 14),
                                        SizedBox(width: 4),
                                        Text('Perbesar', style: TextStyle(color: Colors.white, fontSize: 11)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (post.allImages.length > 1) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: List.generate(post.allImages.length, (idx) {
                                return InkWell(
                                  onTap: () => _openImageLightbox(post.allImages, idx),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: Image.network(
                                      post.allImages[idx],
                                      width: 44,
                                      height: 44,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Container(
                                        width: 44,
                                        height: 44,
                                        color: AdminTheme.background,
                                        child: const Icon(Icons.broken_image_rounded, size: 16),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ],
                      ),
              ),
              const SizedBox(width: 18),

              // Metadata & description
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      post.name.isEmpty ? '(Tanpa Judul)' : post.name,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AdminTheme.textPrimary),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        _metaTag(Icons.pets_rounded, '${post.petTypeName} • ${post.petRace.isEmpty ? '-' : post.petRace} • ${post.genderName}'),
                        _metaTag(Icons.location_on_outlined, post.city),
                        _metaTag(Icons.person_outline_rounded, '${post.ownerName} (${post.ownerEmail})'),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AdminTheme.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AdminTheme.border),
                      ),
                      child: Text(
                        post.desc.isEmpty ? '(Tidak ada deskripsi)' : post.desc,
                        style: const TextStyle(fontSize: 13.5, color: AdminTheme.textPrimary, height: 1.4),
                      ),
                    ),
                    if (post.rejectionReason != null && post.rejectionReason!.trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AdminTheme.warningLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Alasan Penolakan: ${post.rejectionReason}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AdminTheme.brandDark),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),

                    // Action buttons
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        if (post.status != 'paid')
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AdminTheme.success,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () => _approvePost(post),
                            icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                            label: const Text('Setujui & Tayangkan', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        if (post.status != 'rejected')
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AdminTheme.danger,
                              side: const BorderSide(color: AdminTheme.danger),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () => _showRejectDialog(post),
                            icon: const Icon(Icons.block_rounded, size: 17),
                            label: const Text('Tolak', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        IconButton(
                          tooltip: 'Hapus Posting',
                          onPressed: () => _confirmDelete(post),
                          icon: const Icon(Icons.delete_outline_rounded, color: AdminTheme.danger),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metaTag(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AdminTheme.textMuted),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12.5, color: AdminTheme.textSecondary)),
      ],
    );
  }
}
