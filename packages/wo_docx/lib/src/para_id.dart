// Paragraph ids (w14:paraId).

part of '../wo_docx.dart';

final RegExp _paraIdPattern = RegExp(r'^[0-9A-F]{8}$');

/// Whether [id] is a valid `w14:paraId`: eight upper case hex digits with a
/// value below 0x80000000, as required by [MS-DOCX].
bool woIsValidParaId(String id) {
  if (!_paraIdPattern.hasMatch(id)) {
    return false;
  }
  return int.parse(id, radix: 16) < 0x80000000;
}
