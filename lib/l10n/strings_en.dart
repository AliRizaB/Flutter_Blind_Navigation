import 'package:flutter_blind_navigation/l10n/app_strings.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';

/// English strings. Place names, stairs guidance and warning notes come from
/// the data and are read as written there (Turkish in the pilot).
class EnStrings extends AppStrings {
  const EnStrings();

  static String _cap(String s) => '${s[0].toUpperCase()}${s.substring(1)}';

  static String _byKind(NodeKind kind) =>
      kind == NodeKind.elevator ? 'the elevator' : 'the stairs';

  static String _plural(int n, String one, String many) => n == 1 ? one : many;

  // Numbers, distance, place names ---------------------------------------

  @override
  String get decimalSeparator => '.';

  @override
  String distance(String meters, [int? steps]) => steps == null
      ? '$meters meters'
      : '$meters meters (about $steps ${_plural(steps, 'step', 'steps')})';

  @override
  String get and => 'and';

  @override
  String roomNumber(String digits) => 'room $digits';

  @override
  String floorName(int floor) => floor == 0 ? 'ground floor' : 'floor $floor';

  @override
  String onFloor(int floor) =>
      floor == 0 ? 'on the ground floor' : 'on floor $floor';

  @override
  String toFloor(int floor) =>
      floor == 0 ? 'to the ground floor' : 'to floor $floor';

  @override
  String turn(TurnDirection direction) => switch (direction) {
    TurnDirection.left => 'Turn left',
    TurnDirection.right => 'Turn right',
    TurnDirection.forward => 'Go straight',
    TurnDirection.backward => 'Turn around',
    TurnDirection.upStairs => 'Go up the stairs',
    TurnDirection.downStairs => 'Go down the stairs',
    TurnDirection.upElevator => 'Take the elevator up',
    TurnDirection.downElevator => 'Take the elevator down',
  };

  @override
  String door(DoorSide side) => switch (side) {
    DoorSide.left => 'the door on your left',
    DoorSide.right => 'the door on your right',
    DoorSide.front => 'the door in front of you',
  };

  @override
  String? facing(NodeKind kind) => switch (kind) {
    NodeKind.room => 'Stand with your back to the door',
    NodeKind.entrance => 'Stand with your back to the entrance door',
    NodeKind.elevator => 'Stand with your back to the elevator door',
    NodeKind.stairs => 'Stand with your back to the stairs',
    NodeKind.waypoint => null,
  };

  @override
  String transitionLabel(NodeKind kind) =>
      kind == NodeKind.elevator ? 'Elevator' : 'Stairs';

  @override
  String sideLabel(String side, String label) {
    final english = switch (side) {
      'sağ' => 'Right',
      'sol' => 'Left',
      _ => _cap(side),
    };
    return '$english ${label.toLowerCase()}';
  }

  // Route sentences -------------------------------------------------------

  @override
  String routeReady(String place, String distance) =>
      'Route to $place is ready. Total $distance.';
  @override
  String get firstPrefix => 'First, ';
  @override
  String get thenPrefix => 'Then ';
  @override
  String get lastPrefix => 'Finally, ';
  @override
  String nextPoint(String place) => 'Next point: $place';
  @override
  String arrivalPoint(String place) => 'Destination: $place';
  @override
  String pointNumber(int id) => 'point $id';
  @override
  String moveForward(String distance) => 'Go straight for $distance.';
  @override
  String moveTurn(TurnDirection turn, String distance) =>
      '${this.turn(turn)} and walk $distance.';
  @override
  String moveFloor(TurnDirection turn, String meters) =>
      '${this.turn(turn)} ($meters meters).';
  @override
  String arrivedFull(String name) => 'You have arrived: $name.';
  @override
  String get arrivalHintStairs =>
      'There is no card here; you are at the top of the stairs.';
  @override
  String get arrivalHintUnbound =>
      'This point has no card yet; arrival cannot be confirmed.';
  @override
  String get arrivalHintRoom => 'Scan the card at the door.';
  @override
  String get arrivalHintPoint => 'Scan the card here.';

  // Floor change ----------------------------------------------------------

  @override
  List<String> transitionPrompt(
    NavigationNode destination,
    List<TransitionOption> options,
  ) {
    final question = options.map((o) => _byKind(o.kind)).join(' or ');
    final words = options.map((o) => '"${o.label.toLowerCase()}"').toSet();
    return [
      '${shortPlaceName(destination.name)} is ${onFloor(destination.floor!)}. '
          'Do you want to take $question?',
      for (final o in options)
        o.route.isEmpty
            ? '${o.label}: where you are.'
            : '${o.label}: '
                  '${formatMeters(o.route.totalDistanceMeters)} meters away.',
      'To choose, say ${words.join(' or ')} or tap the button on the '
          'screen.',
    ];
  }

  @override
  String transitionRouteSummary(
    NavigationNode destination,
    TransitionOption option,
    String legDistance, {
    String? tripDistance,
  }) =>
      '${shortPlaceName(destination.name)} is ${onFloor(destination.floor!)}. '
      '${tripDistance == null ? '' : 'Total walk $tripDistance; you will '
                'change floors by ${_byKind(option.kind)}. '}'
      'First go to ${option.here.name}: '
      '${tripDistance == null ? 'total ' : ''}$legDistance.';

  @override
  String transitionTripIntro(
    NavigationNode destination,
    TransitionOption option,
    String tripDistance,
  ) =>
      '${shortPlaceName(destination.name)} is ${onFloor(destination.floor!)}. '
      'Total walk $tripDistance; you will change floors by '
      '${_byKind(option.kind)}.';

  @override
  String stairsFallback(TransitionOption option) =>
      '${turn(floorChangeDirection(option))} '
      '${toFloor(option.there.floor!)}.';

  @override
  String get transitionArrivalHint =>
      'Scan the card; you will get the floor change instruction.';

  @override
  List<String> floorChangeInstructions(
    NavigationNode destination,
    TransitionOption option, {
    required bool repeat,
  }) {
    final targetFloor = option.there.floor!;
    final move = turn(floorChangeDirection(option));
    final hasGuidance =
        option.here.kind == NodeKind.stairs &&
        (option.here.stairsGuidance?.trim().isNotEmpty ?? false);
    final dest = shortPlaceName(destination.name);
    return [
      repeat
          ? 'You are still ${onFloor(option.here.floor!)}; the floor has not '
                'changed.'
          : '${option.here.name} confirmed.',
      hasGuidance
          ? stairsInstruction(option)
          : '$move ${toFloor(targetFloor)}.',
      option.there.nfcId == null
          ? 'The ${option.there.name} card ${onFloor(targetFloor)} is not set '
                'up yet; scan any set-up card ${onFloor(targetFloor)}. The '
                'route to $dest will continue from there.'
          : '${_cap(onFloor(targetFloor))}, scan the ${option.there.name} '
                'card. The route to $dest will continue from there.',
    ];
  }

  // Main flow -------------------------------------------------------------

  @override
  String get needsLocation =>
      'First scan the NFC card where you are. A route cannot be planned '
      'without a starting point.';
  @override
  String get emptyDestination =>
      'I did not understand the destination. Please say where you want to '
      'go again.';
  @override
  String get noRoute => 'No route was found from here to the destination.';
  @override
  String get databaseError =>
      'The route data could not be read. Please try again.';
  @override
  String get error => 'An unexpected error occurred while planning the route.';
  @override
  String get repeatHint => 'To hear the route again, say "repeat".';
  @override
  String get repeatHintMulti =>
      'To hear the route again, say "repeat"; for the whole route, say '
      '"full route".';
  @override
  String get continueHint => 'I will continue when you scan the card there.';
  @override
  String get unknownTag =>
      'This card is not registered. Please scan another card.';
  @override
  String get nothingToRepeat =>
      'There is nothing to repeat. First say where you want to go.';
  @override
  String get noActiveRoute => 'There is no active route.';
  @override
  String get onRoute => 'You are on the right way.';
  @override
  String get listening => 'Listening.';
  @override
  String get offRoute => 'You left the route. A new route was planned.';
  @override
  String get declined => 'Okay. Please say where you want to go again.';
  @override
  String get whereUnknown =>
      'Your location is not known yet. Scan the nearest NFC card.';
  @override
  String get noPlaces => 'There are no registered places yet.';
  @override
  String get nfcOff =>
      "Your phone's NFC is off. Turn it on in Settings to find your "
      'location.';
  @override
  String get nfcMissing =>
      'This phone has no NFC. Location cards cannot be read.';
  @override
  String get nfcOn => 'NFC is on. You can scan location cards.';
  @override
  String get stepByStepHint => 'Say "okay" when you are ready.';
  @override
  String get notHeardRetry => 'I did not hear you. Please say it again.';
  @override
  String get notHeard => 'I did not hear you. Tap the microphone to try again.';
  @override
  String get notHeardStep =>
      'I did not hear you. When ready, tap the microphone and say "okay".';
  @override
  String get lastStep => 'This is the last step.';
  @override
  String get noMoreSteps =>
      'There are no more steps. Say "repeat" to hear the last step again.';
  @override
  String get firstStepAlready => 'You are at the first step.';
  @override
  String get stepPanelIntro =>
      'Step screen opened. At the bottom, "Previous step" is on the left and '
      '"Next step" on the right; "Talk" is in the middle; at the top, '
      '"Close" is on the left and "Where am I" on the right.';
  @override
  String get stepPanelIntroShort => 'Step screen opened.';
  @override
  String get stairsWalkHint =>
      'When you reach the stairs, say "okay"; I will read the stairs '
      'instruction.';
  @override
  String get stairsWalkHintPanel => 'The next step is the stairs instruction.';
  @override
  String get cancelled => 'Route cancelled. Say where you want to go.';
  @override
  String get stepPanelClosed =>
      'Step screen closed. Voice commands still work.';
  @override
  String get waitCard =>
      'I will continue when you scan the card on the other floor.';
  @override
  String get stepAsk =>
      'Say your step length in centimeters. For example: my step is 65 '
      'centimeters.';
  @override
  String get placesError => 'The registered places could not be read.';

  @override
  String get lostSearch =>
      'Stop and find the nearest NFC card and scan it; cards are on the '
      'walls next to doors. When you scan it, the route is planned again '
      'from there.';
  @override
  String get lostUnknown => 'Your location is not known yet. $lostSearch';
  @override
  String lostLast(String name, {required bool estimated}) => estimated
      ? 'Your estimated location: ${shortPlaceName(name)}; not confirmed by '
            'a card.'
      : 'Last card scanned: ${shortPlaceName(name)}.';
  @override
  String lostNearest(List<(String, String)> places) =>
      'Nearest cards from there: '
      '${places.map((p) => '${shortPlaceName(p.$1)}, ${p.$2}').join('; ')}.';
  @override
  String lostStep(String target, String stepSentence) =>
      'Destination: $target. Current step: $stepSentence';

  @override
  String calibrationIntro(double meters) =>
      'Step measuring. Scan the start card, Test 1. Then walk straight, '
      'count your steps and scan the end card, Test 2, '
      '${formatMeters(meters)} meters ahead. To stop, say "cancel test".';
  @override
  String get calibrationStarted =>
      'Start card scanned. Now walk straight to the end card and count your '
      'steps. When you scan the end card, I will ask how many steps you '
      'took.';
  @override
  String get calibrationNeedStart =>
      'This is the end card. First scan the start card, Test 1.';
  @override
  String get calibrationAsk =>
      'End card scanned. How many steps did you take? Say the number.';
  @override
  String get calibrationAskAgain =>
      'I did not understand the number. How many steps did you take? For '
      'example: fifteen.';
  @override
  String get calibrationNotRunning => 'No step test is running.';
  @override
  String get calibrationCancelled => 'Step measuring stopped.';
  @override
  String calibrationSaved(double meters, int steps, double length) =>
      '$steps steps in ${formatMeters(meters)} meters. Your step length of '
      'about ${(length * 100).round()} centimeters was saved.';
  @override
  String calibrationOdd(double meters, int steps) =>
      '$steps steps in ${formatMeters(meters)} meters is an unusual result; '
      'it was not saved. To try again, say "find my step".';

  @override
  String pickerIntro(int count) =>
      'Destination list opened, $count ${_plural(count, 'place', 'places')}. '
      'Tap a place to hear its name; tap the same place again to choose it. '
      'To go back, tap the Back button at the top left.';
  @override
  String pickerPreview(String name, int? floor) =>
      '${shortPlaceName(name)}'
      '${floor == null ? '' : ', ${floorName(floor)}'}. Tap again to choose.';

  @override
  String continuing(NavigationNode target) =>
      'Destination: ${shortPlaceName(target.name)}. The route continues.';
  @override
  String continuingVia(NavigationNode target, TransitionOption option) =>
      '${shortPlaceName(target.name)} is ${onFloor(target.floor!)}. The route '
      'continues; first go to ${option.here.name}.';
  @override
  String stepCount(int n) => '$n ${_plural(n, 'step', 'steps')} in total.';
  @override
  String stepSentence(int index, String line) => 'Step ${index + 1}: $line';
  @override
  String stepTitle(int number, int total) => 'Step $number / $total';
  @override
  String stepRangeTitle(int first, int last, int total) =>
      'Steps $first–$last / $total';
  @override
  String get floorChangeTitle => 'Floor change';
  @override
  String stairsLine(String guidance) => 'Stairs: $guidance';

  @override
  String notFound(String spoken) =>
      'No registered destination called "${spoken.trim()}" was found.';
  @override
  String ambiguousSame(String spoken, int count) =>
      'There are $count registered places called "${spoken.trim()}". The '
      'route was not started because the destination is unclear.';
  @override
  String ambiguousList(String spoken, List<String> names) =>
      'Several places match "${spoken.trim()}": ${names.join(', ')}. Please '
      'say the full name.';
  @override
  String ambiguousPeople(String spoken, List<String> names) =>
      '${names.length} places match "${spoken.trim()}": ${names.join('; ')}. '
      "Say the room code or the person's name.";
  @override
  String noTransition(NavigationNode destination) =>
      '${shortPlaceName(destination.name)} is ${onFloor(destination.floor!)}, '
      'but no usable elevator or stairs were found to change floors.';
  @override
  String unboundTransitions(
    NavigationNode destination,
    List<NavigationNode> unbound,
  ) =>
      '${shortPlaceName(destination.name)} is ${onFloor(destination.floor!)}. '
      'The route could not start because the card of '
      '${unbound.map((n) => n.name).join(' and ')} is not set up yet.';
  @override
  String remainingVia(String name, String via, String distance) =>
      'Destination: ${shortPlaceName(name)}. $distance left to $via, where '
      'you will change floors.';
  @override
  String confirm(String name) {
    final trimmed = name.trim();
    final place = isRoomCodeName(trimmed)
        ? 'room $trimmed'
        : shortPlaceName(trimmed);
    return 'Do you want to go to $place? Say yes or no.';
  }

  @override
  String alreadyThere(String name) =>
      'You are already at the destination: ${shortPlaceName(name)}.';
  @override
  String arrived(String name, [DoorSide? door]) =>
      'You have arrived: ${shortPlaceName(name)}'
      '${door == null ? '' : ', ${this.door(door)}'}.';
  @override
  String location(String name) => 'Your location: ${shortPlaceName(name)}.';
  @override
  String stairsDonePrompt(TransitionOption option, {bool panel = false}) =>
      'When you finish the stairs and get '
      '${toFloor(option.there.floor!)}, '
      '${panel ? 'go to the next step.' : 'say "okay".'}';
  @override
  String stairsArrived(NavigationNode node) =>
      'You took the stairs ${toFloor(node.floor!)}. Your estimated '
      'location: ${shortPlaceName(node.name)}.';
  @override
  String locationEstimated(String name) =>
      'Your estimated location: ${shortPlaceName(name)}. Not confirmed by a '
      'card; scan the first card on the way.';
  @override
  String places(List<String> names) =>
      'Registered places: ${names.map(shortPlaceName).join(', ')}.';
  @override
  String remaining(String name, String distance) =>
      'Destination: ${shortPlaceName(name)}. $distance left.';
  @override
  String whereTarget(String target, String next) =>
      'Destination: $target. $next';
  @override
  String stepSaved(double meters) =>
      'Step length of ${(meters * 100).round()} centimeters saved.';

  @override
  String get rateNormal => 'Speaking at normal speed.';
  @override
  String get rateSlowest => 'This is the slowest speed.';
  @override
  String get rateFastest => 'This is the fastest speed.';
  @override
  String get rateSlower => 'Speaking slower.';
  @override
  String get rateFaster => 'Speaking faster.';

  // Screen ----------------------------------------------------------------

  @override
  String get appTitle => 'Digital Campus Assistant';
  @override
  String get appSubtitle => 'Indoor Navigation';
  @override
  String get debugTooltip => 'Package test screen (developer)';
  @override
  String get manualSelect => 'Choose a place manually';
  @override
  String get manualSelectHint =>
      'Tap to open the list of places and choose where you want to go.';
  @override
  String get manualSelectSubtitle => 'Choose where to go from the list';
  @override
  String get sttUnavailable => 'Speech recognition is unavailable';
  @override
  String get sttNone => 'No speech recognition';
  @override
  String get sttNeedsPermission =>
      'Microphone permission or English speech recognition is required.';
  @override
  String get stopListening => 'Stop listening';
  @override
  String get sayDestination => 'Say destination';
  @override
  String get micHintClassic =>
      'Tap. After "Listening", say where you want to go. Tap again to stop.';
  @override
  String get micHintBig =>
      'Tap. After "Listening", say where you want to go or a command. Tap '
      'again to stop.';
  @override
  String get listeningEllipsis => 'Listening…';
  @override
  String get listeningTapToStop => 'Listening… tap to stop';
  @override
  String heard(String text) => 'Heard: $text';
  @override
  String get tapAndSay => 'Tap and say where you want to go.';
  @override
  String get routeCalculating => 'Planning the route…';
  @override
  String get routeTitle => 'Route';
  @override
  String get openStepPanel => 'Open step screen';
  @override
  String get stepPanelHint =>
      'Opens the large Previous step and Next step buttons; the current step '
      'is read.';
  @override
  String get hereDistance => 'where you are';
  @override
  String metersLong(String meters) => '$meters meters';
  @override
  String metersShort(String meters) => '$meters m';
  @override
  String goWith(String label) => 'Go by ${label.toLowerCase()}';
  @override
  String get nfcMissingShort => 'This phone has no NFC';
  @override
  String get nfcScanning => 'NFC scanning on: waiting for a card';
  @override
  String get nfcStopped => 'NFC scanning off';
  @override
  String get noTagYet => 'No card scanned yet';
  @override
  String tagRead(String uid) => 'Card scanned: $uid';
  @override
  String get locUnverified => 'Location not confirmed';
  @override
  String get locChecking => 'Checking location…';
  @override
  String locVerified(String name) => 'Location confirmed: $name';
  @override
  String locEstimatedStairs(String name) =>
      'Estimated location (by stairs): $name. Confirmed at the first card.';
  @override
  String get locUnknownTag => 'Location not confirmed: unknown card';
  @override
  String get locDbError => 'Location not confirmed: database error';
  @override
  String get nfcSectionTitle => 'Location by NFC';
  @override
  String get nfcStart => 'Start NFC scanning';
  @override
  String get nfcStop => 'Stop NFC scanning';
  @override
  String get nfcHelp =>
      'After starting the scan, hold the top back of your phone near the '
      'nearest card.';

  @override
  String get stepScreen => 'Step screen';
  @override
  String get close => 'Close';
  @override
  String get closeStepScreen => 'Close step screen';
  @override
  String get closeHint =>
      'Top left corner. Returns to the home screen. Directions continue.';
  @override
  String get whereAmI => 'Where am I';
  @override
  String get whereAmIPanelHint => 'Top right corner. $whereAmIHint';
  @override
  String get whereAmIHint =>
      'Says where you are. During a trip it also says the last card, the '
      'current step and the nearest cards; tap it if you are lost.';
  @override
  String get previousStep => 'Previous step';
  @override
  String get previousHint => 'Bottom left. Reads the previous instruction.';
  @override
  String get nextStep => 'Next step';
  @override
  String get nextHint =>
      'Bottom right. Tap when you finished this step; the next instruction '
      'is read. Same as saying "okay".';
  @override
  String get talk => 'Talk';
  @override
  String get talkHint =>
      'Middle. Tap and say a command: "okay", "previous", "repeat", "how far" '
      'or a new destination. The microphone opens only when you tap.';
  @override
  String get choiceScreen => 'Choice screen';
  @override
  String get cancel => 'Cancel';
  @override
  String get cancelHint =>
      'Drops the choice and the destination, back to the home screen.';
  @override
  String get no => 'No';
  @override
  String get noHint => 'I do not want to go there. Left half of the screen.';
  @override
  String get yes => 'Yes';
  @override
  String get yesHint =>
      'I want to go there; the route is planned. Right half of the screen.';
  @override
  String get atYourPlace => 'where you are';
  @override
  String changeFloorHere(String label) =>
      'Change floors by ${label.toLowerCase()}. Where you are.';
  @override
  String changeFloorAway(String label, String meters) =>
      'Change floors by ${label.toLowerCase()}. $meters meters away.';
  @override
  String statusLocation(String name) => 'Location: $name';
  @override
  String statusEstimated(String name) => 'Estimated location: $name';
  @override
  String get statusUnknownTag => 'This card is not registered';
  @override
  String get statusNoLocation => 'Location unknown: scan the nearest card';
  @override
  String get statusIdle => 'Say where you want to go.';
  @override
  String get repeat => 'Repeat';
  @override
  String get repeatButtonHint => 'Reads the last message again.';
  @override
  String get pickFromList => 'Choose from list';
  @override
  String get pickFromListHint =>
      'To choose a destination without speaking. Opens the list of places; '
      'tap a place to hear its name, tap it again to choose it.';

  @override
  String get pickerTitle => 'Choose where to go';
  @override
  String get back => 'Back';
  @override
  String get loadingPlaces => 'Loading places';
  @override
  String get floorUnknownTitle => 'Places without a floor';
  @override
  String get tapAgainToSelect => 'Tap again to choose';
  @override
  String get youAreHere => 'You are here';
  @override
  String get stairsNoCard => 'Stairs (no card)';
  @override
  String get tagNotBound => 'Card not set up yet';
}
