import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';

/// Mikrofon kullanmadan hedef seçme listesi ("Manuel Konum Seç" /
/// "Listeden hedef seç").
///
/// TalkBack kapalıyken liste sesle anlatılır: açılınca kaç yer olduğu ve
/// nasıl seçileceği söylenir; bir yere ilk dokunuş adını okur, aynı yere
/// ikinci dokunuş seçer. TalkBack açıkken TalkBack adı okur ve çift
/// dokunuş doğrudan seçer.
///
/// Yerler her açılışta veritabanından okunur
/// ([HomeController.selectablePlaces]); saha verisiyle eklenen yeni NFC
/// noktaları da listede görünür. Etiketsiz ara noktalar listelenmez.
/// Seçilen yer bu sayfanın sonucu olarak döner; rotayı ana ekran başlatır.
class PlacePickerPage extends StatefulWidget {
  const PlacePickerPage({super.key});

  @override
  State<PlacePickerPage> createState() => _PlacePickerPageState();
}

class _PlacePickerPageState extends State<PlacePickerPage> {
  final HomeController controller = Get.find<HomeController>();
  late final Future<List<NavigationNode>> _places = controller
      .selectablePlaces()
      .then((places) {
        if (mounted && places.isNotEmpty && !controller.screenReaderOn()) {
          controller.announce(RouteMessages.pickerIntro(places.length));
        }
        return places;
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gidilecek yeri seçin'),
        leading: IconButton(
          tooltip: 'Geri',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: FutureBuilder<List<NavigationNode>>(
              future: _places,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Yerler yükleniyor',
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return const _Message(RouteMessages.placesError);
                }
                final places = snapshot.data!;
                if (places.isEmpty) {
                  return const _Message(RouteMessages.noPlaces);
                }
                return _PlaceList(
                  places: places,
                  currentId: controller.currentNode.value?.id,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaceList extends StatefulWidget {
  final List<NavigationNode> places;
  final int? currentId;

  const _PlaceList({required this.places, required this.currentId});

  @override
  State<_PlaceList> createState() => _PlaceListState();
}

class _PlaceListState extends State<_PlaceList> {
  /// TalkBack kapalıyken adı okunmuş, ikinci dokunuşu bekleyen yer.
  int? _armedId;

  void _onTap(NavigationNode place) {
    final controller = Get.find<HomeController>();
    if (controller.screenReaderOn() || _armedId == place.id) {
      Navigator.of(context).pop(place);
      return;
    }
    setState(() => _armedId = place.id);
    controller.announce(
      RouteMessages.pickerPreview(place.name, place.floor),
    );
  }

  @override
  Widget build(BuildContext context) {
    final places = widget.places;
    final currentId = widget.currentId;
    final text = Theme.of(context).textTheme;
    final floors = places.map((p) => p.floor).toSet().length;
    final children = <Widget>[];
    int? lastFloor;
    var first = true;
    for (final place in places) {
      // Birden fazla kat varsa kat başlıkları gösterilir.
      if (floors > 1 && (first || place.floor != lastFloor)) {
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Semantics(
              header: true,
              child: Text(
                _floorTitle(place.floor),
                style: text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
        );
      }
      first = false;
      lastFloor = place.floor;
      children.add(
        _PlaceTile(
          place,
          isHere: place.id == currentId,
          armed: place.id == _armedId,
          onTap: () => _onTap(place),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: children,
    );
  }
}

String _floorTitle(int? floor) {
  if (floor == null) return 'Kat bilgisi olmayan yerler';
  final name = floorName(floor);
  return name[0].toUpperCase() + name.substring(1);
}

class _PlaceTile extends StatelessWidget {
  final NavigationNode place;
  final bool isHere;
  final bool armed;
  final VoidCallback onTap;

  const _PlaceTile(
    this.place, {
    required this.isHere,
    required this.armed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final details = [
      if (armed) 'Seçmek için yeniden dokunun',
      if (isHere) 'Buradasınız',
      if (place.isCardless)
        'Merdiven (kart yok)'
      else if (place.nfcId == null)
        'Etiketi henüz eşleştirilmedi',
    ];
    return ListTile(
      minTileHeight: 64,
      selected: armed,
      selectedTileColor: AppColors.background,
      leading: Icon(
        isHere ? Icons.my_location : Icons.place_outlined,
        color: AppColors.petrol,
      ),
      title: Text(
        shortPlaceName(place.name),
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: details.isEmpty ? null : Text(details.join('. ')),
      onTap: onTap,
    );
  }
}

class _Message extends StatelessWidget {
  final String text;

  const _Message(this.text);

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ),
  );
}
