import 'dart:io';

import 'package:flutter/services.dart';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Tekstherkenning van Google ML Kit, op het toestel zelf (geen internet nodig).
bool get kanFotosLezen => Platform.isAndroid || Platform.isIOS;

/// Leest de tekst van een foto, in leesvolgorde (blok voor blok).
Future<String> tekstUitFoto(String pad) async {
  final herkenner = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final resultaat = await herkenner.processImage(InputImage.fromFilePath(pad));
    return [for (final blok in resultaat.blocks) blok.text].join('\n');
  } finally {
    await herkenner.close();
  }
}

const _kanaal = MethodChannel('recepten/import');

/// Zet de eerste pagina's van een PDF om in plaatjes (PNG-bestanden), via Android zelf.
Future<List<String>> pdfPaginas(String pad, {int max = 3}) async => [
  ...?(await _kanaal.invokeListMethod<String>('pdfPaginas', {'pad': pad, 'max': max})),
];
