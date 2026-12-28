import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

class FileAssetLoader extends AssetLoader {
  const FileAssetLoader();

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async {
    final file = File(
      'assets/translations/generated/${locale.languageCode}.json',
    );
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}
