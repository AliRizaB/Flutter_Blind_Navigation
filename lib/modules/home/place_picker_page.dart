import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';

/// Mikrofon kullanmadan hedef seçme listesi ("Listeden hedef seç") ya da
/// ([forLocation]) bulunulan yeri seçme listesi (yalnızca kartı bağlı
/// yerler). Hedef listesinin başında "Konumumu listeden seç" satırı konum
/// listesini açar.
///
/// Liste okunamazsa ya da boşsa bu, ekranda yazmakla kalmaz, sesle de
/// söylenir: yalnızca sese güvenen kullanıcı sessizlikte beklemesin.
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
  /// Konum listesi mi (hedef değil)?
  final bool forLocation;

  /// Hedef seçildi ama konum bilinmiyor: tanıtımdan önce "Önce bulunduğunuz
  /// yeri seçin." söylenir (tek konuşma; ayrı söylenince kesiliyordu).
  final bool locationNeeded;

  const PlacePickerPage({
    super.key,
    this.forLocation = false,
    this.locationNeeded = false,
  });

  @override
  State<PlacePickerPage> createState() => _PlacePickerPageState();
}

class _PlacePickerPageState extends State<PlacePickerPage> {
  final HomeController controller = Get.find<HomeController>();
  late final Future<List<NavigationNode>> _places =
      (widget.forLocation
              ? controller.selectableLocations()
              : controller.selectablePlaces())
          .then(
            (places) {
              if (!mounted) return places;
              if (places.isEmpty) {
                controller.announce(l10n.noPlaces);
                return places;
              }
              // TalkBack açıksa liste tanıtımı okunmaz: TalkBack sayfa
              // başlığını ve öğeleri kendisi okur. Konumun neden sorulduğu
              // ise (önceden de olduğu gibi) her durumda söylenir.
              final talkBack = controller.screenReaderOn();
              final intro = [
                if (widget.locationNeeded) l10n.pickLocationFirst,
                if (!talkBack)
                  ?controller.listIntro(
                    places.length,
                    forLocation: widget.forLocation,
                  ),
              ].join(' ');
              if (intro.isNotEmpty) controller.announce(intro);
              return places;
            },
            onError: (Object error, StackTrace stack) {
              if (mounted) controller.announce(l10n.placesError);
              Error.throwWithStackTrace(error, stack);
            },
          );

  /// Hedef listesinden konum listesini açar; seçilen yer konum olur.
  Future<void> _pickLocation() async {
    final here = await Navigator.of(context).push<NavigationNode>(
      MaterialPageRoute(
        builder: (_) => const PlacePickerPage(forLocation: true),
      ),
    );
    if (here == null || !mounted) return;
    await controller.selectLocation(here);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.forLocation ? l10n.locationPickerTitle : l10n.pickerTitle,
        ),
        leading: IconButton(
          tooltip: l10n.back,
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
                  return Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: l10n.loadingPlaces,
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return _Message(l10n.placesError);
                }
                final places = snapshot.data!;
                if (places.isEmpty) {
                  return _Message(l10n.noPlaces);
                }
                return _PlaceList(
                  places: places,
                  currentId: controller.currentNode.value?.id,
                  onPickLocation: widget.forLocation ? null : _pickLocation,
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

  /// Verilirse listenin başında "Konumumu listeden seç" satırı olur.
  final VoidCallback? onPickLocation;

  const _PlaceList({
    required this.places,
    required this.currentId,
    this.onPickLocation,
  });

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
    controller.announce(l10n.pickerPreview(place.name, place.floor));
  }

  @override
  Widget build(BuildContext context) {
    final places = widget.places;
    final currentId = widget.currentId;
    final text = Theme.of(context).textTheme;
    final floors = places.map((p) => p.floor).toSet().length;
    final children = <Widget>[
      if (widget.onPickLocation != null)
        ListTile(
          minTileHeight: 64,
          leading: const Icon(Icons.my_location, color: AppColors.petrol),
          title: Text(
            l10n.pickLocation,
            style: text.titleMedium?.copyWith(
              color: AppColors.petrol,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(l10n.pickLocationHint),
          onTap: widget.onPickLocation,
        ),
    ];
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
  if (floor == null) return l10n.floorUnknownTitle;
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
      if (armed) l10n.tapAgainToSelect,
      if (isHere) l10n.youAreHere,
      if (place.isCardless)
        place.kind == NodeKind.elevator
            ? l10n.elevatorNoCard
            : l10n.stairsNoCard
      else if (place.nfcId == null)
        l10n.tagNotBound,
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
