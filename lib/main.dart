import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:intl/intl.dart';
import 'package:video_thumbnail/video_thumbnail.dart';
import 'package:video_player/video_player.dart';
import 'package:photo_view/photo_view.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Premium Gallery Pro',
      theme: ThemeData(
        primarySwatch: Colors.deepPurple,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.deepPurple,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.light,
        ),
      ),
      home: GalleryTabs(),
      debugShowCheckedModeBanner: false,
    );
  }
}

// Enums for different filter types
enum ResolutionFilter {
  all,
  sd,      // 480p
  hd,      // 720p
  fhd,     // 1080p
  qhd,     // 1440p
  uhd,     // 4K
  uhd8k,   // 8K
}

enum FrameRateFilter {
  all,
  fps24,
  fps25,
  fps30,
  fps50,
  fps60,
  fps120,
}

enum AspectRatioFilter {
  all,
  ratio16_9,    // 16:9
  ratio9_16,    // 9:16
  ratio4_3,     // 4:3
  ratio3_4,     // 3:4
  ratio1_1,      // 1:1 (Square)
  ratio21_9,     // 21:9
  ratio3_2,      // 3:2
  ratio2_3,      // 2:3
}

enum ViewMode {
  grid,
  list,
}

class MediaInfo {
  final AssetEntity asset;
  final double? frameRate;
  final String resolution;
  final String pixelDimensions;
  final String aspectRatio;
  final int fileSizeBytes;

  MediaInfo({
    required this.asset,
    this.frameRate,
    required this.resolution,
    required this.pixelDimensions,
    required this.aspectRatio,
    required this.fileSizeBytes,
  });
}

class GalleryTabs extends StatefulWidget {
  @override
  _GalleryTabsState createState() => _GalleryTabsState();
}

class _GalleryTabsState extends State<GalleryTabs> with TickerProviderStateMixin {
  late TabController _tabController;
  bool isLoading = true;
  
  // Filter states
  ResolutionFilter selectedResolution = ResolutionFilter.all;
  FrameRateFilter selectedFrameRate = FrameRateFilter.all;
  AspectRatioFilter selectedAspectRatio = AspectRatioFilter.all;
  ViewMode viewMode = ViewMode.grid;
  
  // Selection states
  bool isSelectionMode = false;
  Set<String> selectedMediaIds = <String>{};
  
  // Media lists
  List<AssetEntity> allPhotos = [];
  List<AssetEntity> whatsappImages = [];
  List<AssetEntity> downloadImages = [];
  List<AssetEntity> screenshotImages = [];
  List<AssetEntity> videos = [];

  // Media info cache
  Map<String, MediaInfo> mediaInfoCache = {};

  // Resolution definitions
  final Map<ResolutionFilter, Map<String, int>> resolutionDefs = {
    ResolutionFilter.sd: {'width': 854, 'height': 480},
    ResolutionFilter.hd: {'width': 1280, 'height': 720},
    ResolutionFilter.fhd: {'width': 1920, 'height': 1080},
    ResolutionFilter.qhd: {'width': 2560, 'height': 1440},
    ResolutionFilter.uhd: {'width': 3840, 'height': 2160},
    ResolutionFilter.uhd8k: {'width': 7680, 'height': 4320},
  };

  // Frame rate definitions
  final Map<FrameRateFilter, double> frameRateDefs = {
    FrameRateFilter.fps24: 24.0,
    FrameRateFilter.fps25: 25.0,
    FrameRateFilter.fps30: 30.0,
    FrameRateFilter.fps50: 50.0,
    FrameRateFilter.fps60: 60.0,
    FrameRateFilter.fps120: 120.0,
  };

  // Aspect ratio definitions
  final Map<AspectRatioFilter, double> aspectRatioDefs = {
    AspectRatioFilter.ratio16_9: 16/9,
    AspectRatioFilter.ratio9_16: 9/16,
    AspectRatioFilter.ratio4_3: 4/3,
    AspectRatioFilter.ratio3_4: 3/4,
    AspectRatioFilter.ratio1_1: 1.0,
    AspectRatioFilter.ratio21_9: 21/9,
    AspectRatioFilter.ratio3_2: 3/2,
    AspectRatioFilter.ratio2_3: 2/3,
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    fetchMedia();
  }

  Future<void> fetchMedia() async {
    final permission = await PhotoManager.requestPermissionExtend();
    if (!permission.isAuth) {
      PhotoManager.openSetting();
      return;
    }

    List<AssetPathEntity> albums = await PhotoManager.getAssetPathList(
      onlyAll: false,
      type: RequestType.all,
    );

    allPhotos.clear();
    whatsappImages.clear();
    downloadImages.clear();
    screenshotImages.clear();
    videos.clear();
    mediaInfoCache.clear();

    for (final album in albums) {
      final media = await album.getAssetListPaged(page: 0, size: 1000);
      final name = album.name.toLowerCase();

      allPhotos.addAll(media.where((e) => e.type == AssetType.image));
      videos.addAll(media.where((e) => e.type == AssetType.video));

      if (name.contains("whatsapp")) {
        whatsappImages.addAll(media.where((e) => e.type == AssetType.image));
      } else if (name.contains("download")) {
        downloadImages.addAll(media.where((e) => e.type == AssetType.image));
      } else if (name.contains("screenshot")) {
        screenshotImages.addAll(media.where((e) => e.type == AssetType.image));
      }
    }

    // Process media info for all assets
    await _processMediaInfo();

    setState(() {
      isLoading = false;
    });
  }

  Future<void> _processMediaInfo() async {
    final allMedia = [...allPhotos, ...videos];
    
    for (final asset in allMedia) {
      final key = asset.id;
      if (mediaInfoCache.containsKey(key)) continue;

      final resolution = _getResolution(asset.width, asset.height);
      final pixelDimensions = '${asset.width}×${asset.height}';
      final aspectRatio = _getAspectRatio(asset.width, asset.height);
      final fileSizeBytes = 0; // Skip file size for now to make it faster
      
      double? frameRate;
      if (asset.type == AssetType.video) {
        frameRate = await _getVideoFrameRate(asset);
      }

      mediaInfoCache[key] = MediaInfo(
        asset: asset,
        frameRate: frameRate,
        resolution: resolution,
        pixelDimensions: pixelDimensions,
        aspectRatio: aspectRatio,
        fileSizeBytes: fileSizeBytes,
      );
    }
  }

  String _getResolution(int width, int height) {
    if (width >= 7680 && height >= 4320) return '8K';
    if (width >= 3840 && height >= 2160) return '4K';
    if (width >= 2560 && height >= 1440) return 'QHD';
    if (width >= 1920 && height >= 1080) return 'FHD';
    if (width >= 1280 && height >= 720) return 'HD';
    if (width >= 854 && height >= 480) return 'SD';
    return 'Custom';
  }

  String _getAspectRatio(int width, int height) {
    final ratio = width / height;
    const tolerance = 0.01;
    
    if ((ratio - 16/9).abs() < tolerance) return '16:9';
    if ((ratio - 9/16).abs() < tolerance) return '9:16';
    if ((ratio - 4/3).abs() < tolerance) return '4:3';
    if ((ratio - 3/4).abs() < tolerance) return '3:4';
    if ((ratio - 1).abs() < tolerance) return '1:1';
    if ((ratio - 21/9).abs() < tolerance) return '21:9';
    if ((ratio - 3/2).abs() < tolerance) return '3:2';
    if ((ratio - 2/3).abs() < tolerance) return '2:3';
    
    return '${width}:${height}';
  }

  Future<double?> _getVideoFrameRate(AssetEntity asset) async {
    try {
      // This is a simplified approach - in a real app you'd use FFmpeg
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<int> _getFileSize(AssetEntity asset) async {
    try {
      final file = await asset.file;
      if (file != null) {
        return await file.length();
      }
      return 0;
    } catch (e) {
      return 0;
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '${bytes}B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)}KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)}GB';
  }

  bool matchesResolution(MediaInfo mediaInfo) {
    if (selectedResolution == ResolutionFilter.all) return true;
    
    final def = resolutionDefs[selectedResolution]!;
    final width = mediaInfo.asset.width;
    final height = mediaInfo.asset.height;
    
    // Check if resolution matches within tolerance
    const tolerance = 0.1; // 10% tolerance
    final widthMatch = (width - def['width']!).abs() / def['width']! < tolerance;
    final heightMatch = (height - def['height']!).abs() / def['height']! < tolerance;
    
    return widthMatch && heightMatch;
  }

  bool matchesFrameRate(MediaInfo mediaInfo) {
    if (selectedFrameRate == FrameRateFilter.all) return true;
    if (mediaInfo.frameRate == null) return false;
    
    final targetFrameRate = frameRateDefs[selectedFrameRate]!;
    const tolerance = 1.0; // 1 fps tolerance
    
    return (mediaInfo.frameRate! - targetFrameRate).abs() < tolerance;
  }

  bool matchesAspectRatio(MediaInfo mediaInfo) {
    if (selectedAspectRatio == AspectRatioFilter.all) return true;
    
    final targetRatio = aspectRatioDefs[selectedAspectRatio]!;
    final actualRatio = mediaInfo.asset.width / mediaInfo.asset.height;
    const tolerance = 0.01; // 1% tolerance
    
    return (actualRatio - targetRatio).abs() < tolerance;
  }

  List<MediaInfo> getFilteredMedia(List<AssetEntity> mediaList) {
    return mediaList
        .map((asset) => mediaInfoCache[asset.id])
        .where((info) => info != null)
        .cast<MediaInfo>()
        .where((info) => matchesResolution(info) && matchesFrameRate(info) && matchesAspectRatio(info))
        .toList();
  }

  String formatDateTime(DateTime dt) {
    return DateFormat('dd MMM yyyy h:mma').format(dt);
  }

  Widget buildMediaGrid(List<AssetEntity> mediaList) {
    final filteredMedia = getFilteredMedia(mediaList);
    filteredMedia.sort((a, b) => b.asset.createDateTime.compareTo(a.asset.createDateTime));

    if (viewMode == ViewMode.list) {
      return ListView.builder(
        padding: const EdgeInsets.all(8),
        itemCount: filteredMedia.length,
        itemBuilder: (_, index) {
          final mediaInfo = filteredMedia[index];
          return _buildListTile(mediaInfo);
        },
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: filteredMedia.length,
      itemBuilder: (_, index) {
        final mediaInfo = filteredMedia[index];
        return _buildGridItem(mediaInfo);
      },
    );
  }

  Widget _buildGridItem(MediaInfo mediaInfo) {
    final isSelected = selectedMediaIds.contains(mediaInfo.asset.id);
    
    return GestureDetector(
      onTap: () {
        if (isSelectionMode) {
          setState(() {
            if (isSelected) {
              selectedMediaIds.remove(mediaInfo.asset.id);
            } else {
              selectedMediaIds.add(mediaInfo.asset.id);
            }
          });
        } else {
          _openMediaViewer(mediaInfo);
        }
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
            FutureBuilder<Uint8List?>(
              future: mediaInfo.asset.thumbnailDataWithSize(const ThumbnailSize(300, 300)),
          builder: (_, snapshot) {
            if (snapshot.connectionState == ConnectionState.done && snapshot.hasData) {
                  return Image.memory(snapshot.data!, fit: BoxFit.cover);
                }
                return Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.purple.shade200,
                        Colors.blue.shade200,
                        Colors.pink.shade200,
                        Colors.cyan.shade200,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: const Center(child: CircularProgressIndicator()),
                );
              },
            ),
            // Gradient overlay
                  Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withOpacity(0.7),
                    ],
                  ),
                ),
              ),
            ),
            // Resolution badge
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _getResolutionColor(mediaInfo.resolution),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.3),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  mediaInfo.resolution,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            // File size (hidden for now)
            // Positioned(
            //   top: 8,
            //   right: 8,
            //   child: Container(
            //     padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            //     decoration: BoxDecoration(
            //       color: Colors.black.withOpacity(0.7),
            //       borderRadius: BorderRadius.circular(8),
            //     ),
            //     child: Text(
            //       _formatFileSize(mediaInfo.fileSizeBytes),
            //       style: const TextStyle(
            //         color: Colors.white,
            //         fontSize: 9,
            //         fontWeight: FontWeight.w600,
            //       ),
            //     ),
            //   ),
            // ),
            // Aspect ratio
                  Positioned(
              bottom: 8,
              left: 8,
                    child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.deepPurple.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(8),
                ),
                      child: Text(
                  mediaInfo.aspectRatio,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            // Video indicator
            if (mediaInfo.asset.type == AssetType.video)
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.videocam, size: 12, color: Colors.white),
                      if (mediaInfo.frameRate != null) ...[
                        const SizedBox(width: 2),
                        Text(
                          '${mediaInfo.frameRate!.round()}fps',
                          style: const TextStyle(color: Colors.white, fontSize: 8),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            // Selection checkbox
            if (isSelectionMode)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.blue : Colors.white.withOpacity(0.8),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? Colors.blue : Colors.grey,
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    isSelected ? Icons.check : Icons.circle_outlined,
                    color: isSelected ? Colors.white : Colors.grey,
                    size: 20,
                  ),
                ),
              ),
          ],
        ),
      ),
    ));
  }

  Color _getResolutionColor(String resolution) {
    switch (resolution) {
      case '8K': return Colors.red.shade600;
      case '4K': return Colors.orange.shade600;
      case 'QHD': return Colors.yellow.shade700;
      case 'FHD': return Colors.green.shade600;
      case 'HD': return Colors.blue.shade600;
      case 'SD': return Colors.grey.shade600;
      default: return Colors.purple.shade600;
    }
  }

  Widget _buildListTile(MediaInfo mediaInfo) {
    final isSelected = selectedMediaIds.contains(mediaInfo.asset.id);
    
    return GestureDetector(
      onTap: () {
        if (isSelectionMode) {
          setState(() {
            if (isSelected) {
              selectedMediaIds.remove(mediaInfo.asset.id);
            } else {
              selectedMediaIds.add(mediaInfo.asset.id);
            }
          });
        } else {
          _openMediaViewer(mediaInfo);
        }
      },
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            colors: [
              Colors.white,
              Colors.purple.shade50,
              Colors.blue.shade50,
              Colors.pink.shade50,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: ListTile(
          leading: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: FutureBuilder<Uint8List?>(
                future: mediaInfo.asset.thumbnailDataWithSize(const ThumbnailSize(160, 160)),
                builder: (_, snapshot) {
                  if (snapshot.connectionState == ConnectionState.done && snapshot.hasData) {
                    return Image.memory(snapshot.data!, fit: BoxFit.cover);
                  }
                  return Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.deepPurple.shade100, Colors.deepPurple.shade200],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: const Center(child: CircularProgressIndicator()),
                  );
                },
              ),
            ),
          ),
          title: Text(
            mediaInfo.asset.title ?? 'Unknown',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: _getResolutionColor(mediaInfo.resolution),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      mediaInfo.resolution,
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.deepPurple,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      mediaInfo.aspectRatio,
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Dimensions: ${mediaInfo.pixelDimensions}'),
              if (mediaInfo.frameRate != null)
                Text('Frame Rate: ${mediaInfo.frameRate!.round()}fps'),
              Text('Date: ${formatDateTime(mediaInfo.asset.createDateTime)}'),
            ],
          ),
          trailing: isSelectionMode
              ? Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.blue : Colors.grey,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    isSelected ? Icons.check : Icons.circle_outlined,
                    color: Colors.white,
                    size: 20,
                  ),
                )
              : Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: mediaInfo.asset.type == AssetType.video ? Colors.red : Colors.blue,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    mediaInfo.asset.type == AssetType.video ? Icons.videocam : Icons.image,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
        ),
      ),
    ));
  }

  void _openMediaViewer(MediaInfo mediaInfo) {
    if (mediaInfo.asset.type == AssetType.video) {
      _openVideoPlayer(mediaInfo);
    } else {
      _openPhotoViewer(mediaInfo);
    }
  }

  void _openVideoPlayer(MediaInfo mediaInfo) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => VideoPlayerScreen(mediaInfo: mediaInfo),
      ),
    );
  }

  void _openPhotoViewer(MediaInfo mediaInfo) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PhotoViewerScreen(mediaInfo: mediaInfo),
      ),
    );
  }

  Future<void> _shareSelectedMedia() async {
    if (selectedMediaIds.isEmpty) return;

    try {
      // Get all selected media
      final allMedia = [...allPhotos, ...videos, ...whatsappImages, ...downloadImages, ...screenshotImages];
      final selectedMedia = allMedia.where((media) => selectedMediaIds.contains(media.id)).toList();
      
      if (selectedMedia.isEmpty) return;

      // Show share options dialog
      _showShareOptionsDialog(selectedMedia);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error sharing media: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showShareOptionsDialog(List<AssetEntity> selectedMedia) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.blue.shade600, Colors.purple.shade600],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(Icons.share, color: Colors.white, size: 28),
              const SizedBox(width: 12),
              Text(
                'Share ${selectedMedia.length} Item${selectedMedia.length > 1 ? 's' : ''}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildShareOption(
              icon: Icons.photo_camera,
              title: 'Instagram',
              subtitle: 'Share to Instagram Stories/Posts',
              color: Colors.purple,
              onTap: () => _shareToInstagram(selectedMedia),
            ),
            const SizedBox(height: 12),
            _buildShareOption(
              icon: Icons.facebook,
              title: 'Facebook',
              subtitle: 'Share to Facebook',
              color: Colors.blue,
              onTap: () => _shareToFacebook(selectedMedia),
            ),
            const SizedBox(height: 12),
            _buildShareOption(
              icon: Icons.share,
              title: 'Other Apps',
              subtitle: 'Share via other apps',
              color: Colors.grey,
              onTap: () => _shareToOtherApps(selectedMedia),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Widget _buildShareOption({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: () {
        Navigator.pop(context);
        onTap();
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, color: color, size: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _shareToInstagram(List<AssetEntity> selectedMedia) async {
    try {
      // For Instagram, we'll share the first image/video
      if (selectedMedia.isNotEmpty) {
        final file = await selectedMedia.first.file;
        if (file != null) {
          await Share.shareXFiles(
            [XFile(file.path)],
            text: 'Check out this amazing content!',
          );
        }
      }
    } catch (e) {
      _showErrorSnackBar('Error sharing to Instagram: $e');
    }
  }

  Future<void> _shareToFacebook(List<AssetEntity> selectedMedia) async {
    try {
      // For Facebook, we'll share the first image/video
      if (selectedMedia.isNotEmpty) {
        final file = await selectedMedia.first.file;
        if (file != null) {
          await Share.shareXFiles(
            [XFile(file.path)],
            text: 'Check out this amazing content!',
          );
        }
      }
    } catch (e) {
      _showErrorSnackBar('Error sharing to Facebook: $e');
    }
  }

  Future<void> _shareToOtherApps(List<AssetEntity> selectedMedia) async {
    try {
      final List<XFile> files = [];
      for (final media in selectedMedia) {
        final file = await media.file;
        if (file != null) {
          files.add(XFile(file.path));
        }
      }
      
      if (files.isNotEmpty) {
        await Share.shareXFiles(
          files,
          text: 'Check out these amazing photos and videos!',
        );
      }
    } catch (e) {
      _showErrorSnackBar('Error sharing: $e');
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Widget _buildFilterChips() {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.pink.shade100,
            Colors.purple.shade100,
            Colors.blue.shade100,
            Colors.cyan.shade50,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildResolutionChips(),
                  const SizedBox(width: 16),
                  _buildFrameRateChips(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResolutionChips() {
    return Wrap(
      spacing: 8,
      children: ResolutionFilter.values.map((filter) {
        final isSelected = selectedResolution == filter;
        return FilterChip(
          label: Text(_getResolutionLabel(filter)),
          selected: isSelected,
          onSelected: (selected) {
            setState(() {
              selectedResolution = filter;
            });
          },
          backgroundColor: Colors.white,
          selectedColor: _getResolutionColor(_getResolutionLabel(filter)),
          checkmarkColor: Colors.white,
          labelStyle: TextStyle(
            color: isSelected ? Colors.white : Colors.deepPurple,
            fontWeight: FontWeight.w600,
          ),
          elevation: isSelected ? 4 : 1,
          shadowColor: Colors.black.withOpacity(0.3),
        );
      }).toList(),
    );
  }

  Widget _buildFrameRateChips() {
    return Wrap(
      spacing: 8,
      children: FrameRateFilter.values.map((filter) {
        final isSelected = selectedFrameRate == filter;
        return FilterChip(
          label: Text(_getFrameRateLabel(filter)),
          selected: isSelected,
          onSelected: (selected) {
            setState(() {
              selectedFrameRate = filter;
            });
          },
          backgroundColor: Colors.white,
          selectedColor: Colors.orange,
          checkmarkColor: Colors.white,
          labelStyle: TextStyle(
            color: isSelected ? Colors.white : Colors.deepPurple,
            fontWeight: FontWeight.w600,
          ),
          elevation: isSelected ? 4 : 1,
          shadowColor: Colors.black.withOpacity(0.3),
        );
      }).toList(),
    );
  }

  String _getResolutionLabel(ResolutionFilter filter) {
    switch (filter) {
      case ResolutionFilter.all: return 'All';
      case ResolutionFilter.sd: return 'SD (480p)';
      case ResolutionFilter.hd: return 'HD (720p)';
      case ResolutionFilter.fhd: return 'FHD (1080p)';
      case ResolutionFilter.qhd: return 'QHD (1440p)';
      case ResolutionFilter.uhd: return '4K (2160p)';
      case ResolutionFilter.uhd8k: return '8K (4320p)';
    }
  }

  String _getFrameRateLabel(FrameRateFilter filter) {
    switch (filter) {
      case FrameRateFilter.all: return 'All';
      case FrameRateFilter.fps24: return '24fps';
      case FrameRateFilter.fps25: return '25fps';
      case FrameRateFilter.fps30: return '30fps';
      case FrameRateFilter.fps50: return '50fps';
      case FrameRateFilter.fps60: return '60fps';
      case FrameRateFilter.fps120: return '120fps';
    }
  }

  String _getAspectRatioLabel(AspectRatioFilter filter) {
    switch (filter) {
      case AspectRatioFilter.all: return 'All';
      case AspectRatioFilter.ratio16_9: return '16:9';
      case AspectRatioFilter.ratio9_16: return '9:16';
      case AspectRatioFilter.ratio4_3: return '4:3';
      case AspectRatioFilter.ratio3_4: return '3:4';
      case AspectRatioFilter.ratio1_1: return '1:1';
      case AspectRatioFilter.ratio21_9: return '21:9';
      case AspectRatioFilter.ratio3_2: return '3:2';
      case AspectRatioFilter.ratio2_3: return '2:3';
    }
  }

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            // Determine which filters to show based on current tab
            final currentTabIndex = _tabController.index;
            final showAllFilters = currentTabIndex != 0; // All tabs except All Photos
            final showOnlyRatio = currentTabIndex == 0; // Only All Photos tab
            
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.purple.shade600,
                      Colors.blue.shade600,
                      Colors.pink.shade600,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.filter_list, color: Colors.white, size: 28),
                    const SizedBox(width: 12),
                    const Text(
                      'Filter Options',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              content: Container(
                width: MediaQuery.of(context).size.width * 0.9,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Aspect Ratio Filter Section (always shown)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.green.shade50,
                              Colors.teal.shade50,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.green.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.aspect_ratio, color: Colors.green.shade700, size: 20),
                                const SizedBox(width: 8),
                                Text(
                                  'Aspect Ratio Filter',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green.shade700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: AspectRatioFilter.values.map((filter) {
                                final isSelected = selectedAspectRatio == filter;
                                return FilterChip(
                                  label: Text(_getAspectRatioLabel(filter)),
                                  selected: isSelected,
                                  onSelected: (selected) {
                                    setDialogState(() {
                                      selectedAspectRatio = filter;
                                    });
                                  },
                                  backgroundColor: Colors.white,
                                  selectedColor: Colors.green,
                                  checkmarkColor: Colors.white,
                                  labelStyle: TextStyle(
                                    color: isSelected ? Colors.white : Colors.green.shade700,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  elevation: isSelected ? 4 : 1,
                                  shadowColor: Colors.black.withOpacity(0.3),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      // Show other filters only for Videos tab
                      if (showAllFilters) ...[
                        const SizedBox(height: 16),
                        // Resolution Filter Section
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.purple.shade50,
                                Colors.blue.shade50,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.purple.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.high_quality, color: Colors.purple.shade700, size: 20),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Resolution Filter',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.purple.shade700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: ResolutionFilter.values.map((filter) {
                                  final isSelected = selectedResolution == filter;
                                  return FilterChip(
                                    label: Text(_getResolutionLabel(filter)),
                                    selected: isSelected,
                                    onSelected: (selected) {
                                      setDialogState(() {
                                        selectedResolution = filter;
                                      });
                                    },
                                    backgroundColor: Colors.white,
                                    selectedColor: _getResolutionColor(_getResolutionLabel(filter)),
                                    checkmarkColor: Colors.white,
                                    labelStyle: TextStyle(
                                      color: isSelected ? Colors.white : Colors.purple.shade700,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    elevation: isSelected ? 4 : 1,
                                    shadowColor: Colors.black.withOpacity(0.3),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Frame Rate Filter Section
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.orange.shade50,
                                Colors.red.shade50,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.orange.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.speed, color: Colors.orange.shade700, size: 20),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Frame Rate Filter',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.orange.shade700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: FrameRateFilter.values.map((filter) {
                                  final isSelected = selectedFrameRate == filter;
                                  return FilterChip(
                                    label: Text(_getFrameRateLabel(filter)),
                                    selected: isSelected,
                                    onSelected: (selected) {
                                      setDialogState(() {
                                        selectedFrameRate = filter;
                                      });
                                    },
                                    backgroundColor: Colors.white,
                                    selectedColor: Colors.orange,
                                    checkmarkColor: Colors.white,
                                    labelStyle: TextStyle(
                                      color: isSelected ? Colors.white : Colors.orange.shade700,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    elevation: isSelected ? 4 : 1,
                                    shadowColor: Colors.black.withOpacity(0.3),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    setDialogState(() {
                      selectedResolution = ResolutionFilter.all;
                      selectedFrameRate = FrameRateFilter.all;
                      selectedAspectRatio = AspectRatioFilter.all;
                    });
                  },
                  child: Text(
                    'Clear All',
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      // The filters are already updated in the dialog state
                    });
                    Navigator.of(context).pop();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.purple.shade600,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  child: const Text(
                    'Apply Filters',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.purple.shade100,
              Colors.blue.shade50,
              Colors.pink.shade50,
              Colors.white,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          children: [
            // Custom App Bar
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.purple.shade600,
                    Colors.blue.shade600,
                    Colors.pink.shade600,
                    Colors.deepPurple.shade700,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          const Icon(Icons.photo_library, color: Colors.white, size: 28),
                          const Spacer(),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: IconButton(
                              icon: Icon(
                                viewMode == ViewMode.grid ? Icons.view_list : Icons.grid_view,
                                color: Colors.white,
                              ),
                              onPressed: () {
                                setState(() {
                                  viewMode = viewMode == ViewMode.grid ? ViewMode.list : ViewMode.grid;
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.filter_list, color: Colors.white),
                              onPressed: () {
                                _showFilterDialog();
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: IconButton(
                              icon: Icon(
                                isSelectionMode ? Icons.close : Icons.checklist,
                                color: Colors.white,
                              ),
                              onPressed: () {
                                setState(() {
                                  isSelectionMode = !isSelectionMode;
                                  if (!isSelectionMode) {
                                    selectedMediaIds.clear();
                                  }
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.refresh, color: Colors.white),
                              onPressed: () {
                                setState(() {
                                  isLoading = true;
                                });
                                fetchMedia();
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Tab Bar
                    TabBar(
          controller: _tabController,
          isScrollable: true,
                      indicatorColor: Colors.white,
                      indicatorWeight: 3,
                      labelColor: Colors.white,
                      unselectedLabelColor: Colors.white70,
                      labelStyle: const TextStyle(fontWeight: FontWeight.bold),
          tabs: const [
                        Tab(icon: Icon(Icons.image), text: 'All Photos'),
                        Tab(icon: Icon(Icons.videocam), text: 'Videos'),
                        Tab(icon: Icon(Icons.chat), text: 'WhatsApp'),
                        Tab(icon: Icon(Icons.download), text: 'Download'),
                        Tab(icon: Icon(Icons.screenshot_monitor), text: 'Screenshots'),
                      ],
                    ),
          ],
        ),
      ),
            ),
            // Filter Chips (Hidden - now using popup filter)
            // _buildFilterChips(),
            // Content
            Expanded(
              child: isLoading
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.purple.shade600),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Loading your media...',
                            style: TextStyle(
                              color: Colors.purple.shade700,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    )
          : TabBarView(
        controller: _tabController,
        children: [
          buildMediaGrid(allPhotos),
          buildMediaGrid(videos),
          buildMediaGrid(whatsappImages),
          buildMediaGrid(downloadImages),
          buildMediaGrid(screenshotImages),
        ],
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: isSelectionMode && selectedMediaIds.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: _shareSelectedMedia,
              backgroundColor: Colors.blue,
              icon: const Icon(Icons.share, color: Colors.white),
              label: Text(
                'Share (${selectedMediaIds.length})',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            )
          : null,
    );
  }
}

// Video Player Screen
class VideoPlayerScreen extends StatefulWidget {
  final MediaInfo mediaInfo;

  const VideoPlayerScreen({Key? key, required this.mediaInfo}) : super(key: key);

  @override
  _VideoPlayerScreenState createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      final file = await widget.mediaInfo.asset.file;
      if (file != null) {
        _controller = VideoPlayerController.file(file);
        await _controller!.initialize();
        setState(() {
          _isInitialized = true;
        });
      }
    } catch (e) {
      print('Error initializing video: $e');
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.mediaInfo.asset.title ?? 'Video',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showVideoInfo(),
          ),
        ],
      ),
      body: Center(
        child: _isInitialized
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AspectRatio(
                    aspectRatio: _controller!.value.aspectRatio,
                    child: VideoPlayer(_controller!),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                        iconSize: 50,
                        color: Colors.white,
                        onPressed: () {
                          setState(() {
                            if (_isPlaying) {
                              _controller!.pause();
                            } else {
                              _controller!.play();
                            }
                            _isPlaying = !_isPlaying;
                          });
                        },
                      ),
                      const SizedBox(width: 20),
                      IconButton(
                        icon: const Icon(Icons.stop),
                        iconSize: 40,
                        color: Colors.white,
                        onPressed: () {
                          setState(() {
                            _controller!.pause();
                            _controller!.seekTo(Duration.zero);
                            _isPlaying = false;
                          });
                        },
                      ),
                    ],
                  ),
                ],
              )
            : const CircularProgressIndicator(color: Colors.white),
      ),
    );
  }

  void _showVideoInfo() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Video Information'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Resolution: ${widget.mediaInfo.resolution}'),
            Text('Dimensions: ${widget.mediaInfo.pixelDimensions}'),
            Text('Aspect Ratio: ${widget.mediaInfo.aspectRatio}'),
            if (widget.mediaInfo.frameRate != null)
              Text('Frame Rate: ${widget.mediaInfo.frameRate!.round()}fps'),
            Text('Date: ${DateFormat('dd MMM yyyy h:mma').format(widget.mediaInfo.asset.createDateTime)}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

// Photo Viewer Screen
class PhotoViewerScreen extends StatelessWidget {
  final MediaInfo mediaInfo;

  const PhotoViewerScreen({Key? key, required this.mediaInfo}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          mediaInfo.asset.title ?? 'Photo',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showPhotoInfo(context),
          ),
        ],
      ),
      body: FutureBuilder<Uint8List?>(
        future: mediaInfo.asset.originBytes,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done && snapshot.hasData) {
            return PhotoView(
              imageProvider: MemoryImage(snapshot.data!),
              minScale: PhotoViewComputedScale.contained,
              maxScale: PhotoViewComputedScale.covered * 2,
              initialScale: PhotoViewComputedScale.contained,
            );
          }
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        },
      ),
    );
  }

  void _showPhotoInfo(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Photo Information'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Resolution: ${mediaInfo.resolution}'),
            Text('Dimensions: ${mediaInfo.pixelDimensions}'),
            Text('Aspect Ratio: ${mediaInfo.aspectRatio}'),
            Text('Date: ${DateFormat('dd MMM yyyy h:mma').format(mediaInfo.asset.createDateTime)}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}