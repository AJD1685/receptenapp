import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'importeren.dart' show OcrDeel, OcrRegel;

/// Tekstherkenning van Google ML Kit, op het toestel zelf (geen internet nodig).
bool get kanFotosLezen => Platform.isAndroid || Platform.isIOS;

/// Leest de regels van een foto, met de plek waar ze staan.
Future<List<OcrRegel>> regelsUitFoto(String pad) async {
  final herkenner = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final resultaat = await herkenner.processImage(InputImage.fromFilePath(pad));
    OcrDeel deel(String tekst, List<Point<int>> hoeken) =>
        OcrDeel(tekst, [for (final p in hoeken) Point(p.x.toDouble(), p.y.toDouble())]);
    return [
      for (final blok in resultaat.blocks)
        for (final regel in blok.lines)
          OcrRegel(deel(regel.text, regel.cornerPoints), [
            for (final woord in regel.elements) deel(woord.text, woord.cornerPoints),
          ]),
    ];
  } finally {
    await herkenner.close();
  }
}

const _kanaal = MethodChannel('recepten/import');

/// Zet de eerste pagina's van een PDF om in plaatjes (PNG-bestanden), via Android zelf.
Future<List<String>> pdfPaginas(String pad, {int max = 3}) async => [
  ...?(await _kanaal.invokeListMethod<String>('pdfPaginas', {'pad': pad, 'max': max})),
];
