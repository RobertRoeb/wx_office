// Metric compatible substitutes of Microsoft fonts.

part of '../wo_fonts.dart';

const Map<String, String> _substitutes = <String, String>{
  'arial': 'Liberation Sans',
  'helvetica': 'Liberation Sans',
  'times new roman': 'Liberation Serif',
  'courier new': 'Liberation Mono',
  'calibri': 'Carlito',
  'cambria': 'Caladea',
};

/// Returns the free font with the same metrics as [family], or null if
/// there is none. The comparison ignores case.
String? woMetricCompatibleFont(String family) =>
    _substitutes[family.toLowerCase()];
