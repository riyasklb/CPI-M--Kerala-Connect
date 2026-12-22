import 'voter_widgets.dart';

/// Map key for a district name: 'Malappuram' -> 'd-malappuram'.
String fieldMapKey(String? districtName) =>
    'd-${(districtName ?? '').toLowerCase().replaceAll(RegExp('[^a-z]'), '')}';

/// Indian grouping: 1,23,456.
String fieldNumber(int n) => voterNum(n);
