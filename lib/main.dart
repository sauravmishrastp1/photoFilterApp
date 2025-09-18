import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:intl/intl.dart';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gallery Viewer',
      theme: ThemeData(primarySwatch: Colors.indigo),
      home: GalleryTabs(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class GalleryTabs extends StatefulWidget {
  @override
  _GalleryTabsState createState() => _GalleryTabsState();
}


enum AspectRatioFilter {
  all,
  ratio1_1,
  ratio4_5,
  ratio5_4,
  ratio16_9,
  ratio9_16,
  ratio4_3,
  ratio3_4,
  ratio3_2,
  ratio2_3,
  ratio21_9,
  ratio235_1,
  ratio239_1,
}
class _GalleryTabsState extends State<GalleryTabs> with TickerProviderStateMixin {
  late TabController _tabController;
  bool isLoading = true;
  AspectRatioFilter selectedFilter = AspectRatioFilter.all;

  List<AssetEntity> allPhotos = [];
  List<AssetEntity> whatsappImages = [];
  List<AssetEntity> downloadImages = [];
  List<AssetEntity> screenshotImages = [];
  List<AssetEntity> videos = [];


  // Allowed ratios (width/height values)
  final Map<AspectRatioFilter, double> ratioValues = {
    AspectRatioFilter.ratio1_1: 1.0,
    AspectRatioFilter.ratio4_5: 4 / 5,
    AspectRatioFilter.ratio5_4: 5 / 4,
    AspectRatioFilter.ratio16_9: 16 / 9,
    AspectRatioFilter.ratio9_16: 9 / 16,
    AspectRatioFilter.ratio4_3: 4 / 3,
    AspectRatioFilter.ratio3_4: 3 / 4,
    AspectRatioFilter.ratio3_2: 3 / 2,
    AspectRatioFilter.ratio2_3: 2 / 3,
    AspectRatioFilter.ratio21_9: 21 / 9,
    AspectRatioFilter.ratio235_1: 2.35,
    AspectRatioFilter.ratio239_1: 2.39,
  };

  bool matchesAspectRatio(AssetEntity asset) {
    if (selectedFilter == AspectRatioFilter.all) return true;

    final ratio = asset.width / asset.height;
    final target = ratioValues[selectedFilter]!;
    const tolerance = 0.03; // 3% error margin

    return (ratio - target).abs() < tolerance;
  }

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

    for (final album in albums) {
      print('📁 Album: ${album.name}'); // ← Add this

      final media = await album.getAssetListPaged(page: 0, size: 200);
      print('➡️ Found ${media.length} items in ${album.name}');

      for (var asset in media) {
        print('  • ${asset.type} | ${asset.createDateTime}');
      }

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

    setState(() {
      isLoading = false;
    });
  }

  String formatDateTime(DateTime dt) {
    return DateFormat('dd MMM yyyy h:mma').format(dt);
  }

  Widget buildMediaGrid(List<AssetEntity> mediaList) {
    mediaList.sort((a, b) => b.createDateTime.compareTo(a.createDateTime));

    final filteredList = mediaList.where(matchesAspectRatio).toList();

    return GridView.builder(
      padding: const EdgeInsets.all(4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
      ),
      itemCount: filteredList.length,
      itemBuilder: (_, index) {
        final asset = filteredList[index];
        print("Assets height: ${asset.height}");
        print("Assets width: ${asset.width}");

        int w = asset.width;
        int h = asset.height;

// Function to reduce ratio to simplest form
        int gcd(int a, int b) {
          while (b != 0) {
            int t = b;
            b = a % b;
            a = t;
          }
          return a;
        }

        int divisor = gcd(w, h);
        int rw = w ~/ divisor;
        int rh = h ~/ divisor;

// Define only the allowed standard ratios
        Set<String> standardRatios = {
          "4:3",
          "3:4",
          "16:9",
          "9:16",
          "1:1",
          "21:9",
        };

        String reducedRatio = "${rw}:${rh}";
        String detectedRatio = standardRatios.contains(reducedRatio) ? reducedRatio : "Unknown";

        print("ARatio: $detectedRatio");
        return FutureBuilder<Uint8List?>(
          future: asset.thumbnailDataWithSize(ThumbnailSize(200, 200)),
          builder: (_, snapshot) {
            if (snapshot.connectionState == ConnectionState.done && snapshot.hasData) {
              return Stack(
                children: [
                  Positioned.fill(
                    child: Image.memory(snapshot.data!, fit: BoxFit.cover),
                  ),
                  Positioned(
                    bottom: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      color: Colors.black54,
                      child: Text(
                        formatDateTime(asset.createDateTime),
                        style: const TextStyle(color: Colors.white, fontSize: 10),
                      ),
                    ),
                  ),
                  if (asset.type == AssetType.video)
                    const Positioned(
                      top: 4,
                      right: 4,
                      child: Icon(Icons.videocam, size: 18, color: Colors.white70),
                    ),
                ],
              );
            }
            return Container(color: Colors.grey[300]);
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        actions: [
          PopupMenuButton<AspectRatioFilter>(
            icon: const Icon(Icons.filter_alt, color: Colors.white),
            onSelected: (value) {
              setState(() {
                selectedFilter = value;
              });
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: AspectRatioFilter.all, child: Text("All")),
              const PopupMenuItem(value: AspectRatioFilter.ratio1_1, child: Text("1:1")),
              const PopupMenuItem(value: AspectRatioFilter.ratio4_5, child: Text("4:5")),
              const PopupMenuItem(value: AspectRatioFilter.ratio5_4, child: Text("5:4")),
              const PopupMenuItem(value: AspectRatioFilter.ratio16_9, child: Text("16:9")),
              const PopupMenuItem(value: AspectRatioFilter.ratio9_16, child: Text("9:16")),
              const PopupMenuItem(value: AspectRatioFilter.ratio4_3, child: Text("4:3")),
              const PopupMenuItem(value: AspectRatioFilter.ratio3_4, child: Text("3:4")),
              const PopupMenuItem(value: AspectRatioFilter.ratio3_2, child: Text("3:2")),
              const PopupMenuItem(value: AspectRatioFilter.ratio2_3, child: Text("2:3")),
              const PopupMenuItem(value: AspectRatioFilter.ratio21_9, child: Text("21:9")),
              const PopupMenuItem(value: AspectRatioFilter.ratio235_1, child: Text("2.35:1")),
              const PopupMenuItem(value: AspectRatioFilter.ratio239_1, child: Text("2.39:1")),
            ],
          ),
        ],
        backgroundColor: Colors.indigo,
        title: const Text('Media',style: TextStyle(color: Colors.white),),
        bottom: TabBar(
          unselectedLabelColor: Colors.white,
          labelStyle: TextStyle(color: Colors.white,fontSize: 14),
          labelColor: Colors.white,
          indicatorColor: Colors.white,
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(icon: Icon(Icons.image,color: Colors.white,), text: 'All Photos',),
            Tab(icon: Icon(Icons.videocam,color: Colors.white), text: 'Videos'),
            Tab(icon: Icon(Icons.chat,color: Colors.white), text: 'WhatsApp'),
            Tab(icon: Icon(Icons.download,color: Colors.white), text: 'Download'),
            Tab(icon: Icon(Icons.screenshot_monitor,color: Colors.white), text: 'Screenshots'),
          ],
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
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
    );
  }
}
