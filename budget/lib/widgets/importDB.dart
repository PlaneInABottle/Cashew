import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/struct/syncClient.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';

String _importFailureDescriptionKey(DatabaseRestoreError? failure) {
  switch (failure) {
    case DatabaseRestoreError.emptyFile:
    case DatabaseRestoreError.notSqlite:
    case DatabaseRestoreError.malformed:
    case DatabaseRestoreError.unsupportedVersion:
    case DatabaseRestoreError.unsafeSchema:
    case DatabaseRestoreError.invalidSettings:
    case DatabaseRestoreError.integrityFailed:
    case DatabaseRestoreError.dryRunFailed:
      return 'backup-incompatible';
    case DatabaseRestoreError.busy:
    case DatabaseRestoreError.cancelled:
    case DatabaseRestoreError.commitFailed:
    case DatabaseRestoreError.closeFailed:
    case DatabaseRestoreError.activeJournalPresent:
    case DatabaseRestoreError.snapshotFailed:
    case DatabaseRestoreError.swapFailed:
    case DatabaseRestoreError.unsupportedPlatform:
    case null:
      return 'backup-restore-failed';
  }
}

void _showImportFailure(
  BuildContext context,
  DatabaseRestoreError? failure,
) {
  openSnackbar(
    SnackbarMessage(
      title: "error-importing".tr(),
      description: _importFailureDescriptionKey(failure).tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.warning_outlined
          : Icons.warning_rounded,
    ),
  );
}

Future<DatabaseRestoreResult?> importDBFileFromDevice(
    BuildContext context) async {
  // Avoid using a file filter: PlatformException(FilePicker, Unsupported filter....
  FilePickerResult? result;
  try {
    result = await FilePicker.platform.pickFiles();
  } catch (_) {
    _showImportFailure(context, DatabaseRestoreError.commitFailed);
    return null;
  }
  if (result == null) {
    openSnackbar(SnackbarMessage(
      title: "error-importing".tr(),
      description: "no-file-selected".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.warning_outlined
          : Icons.warning_rounded,
    ));
    return null;
  }
  if (result.files.isEmpty) {
    _showImportFailure(context, DatabaseRestoreError.emptyFile);
    return null;
  }

  final pickedFile = result.files.single;
  String fileName = pickedFile.name;
  if (fileName.endsWith('.sql') == false &&
      fileName.endsWith('.sqlite') == false) {
    openSnackbar(SnackbarMessage(
      title: "import-warning".tr(),
      description: "import-warning-description".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.warning_outlined
          : Icons.warning_rounded,
    ));
  }

  try {
    if (kIsWeb) {
      await cancelAndPreventSyncOperation();
      Uint8List? fileBytes = pickedFile.bytes;
      if (fileBytes == null) {
        _showImportFailure(context, DatabaseRestoreError.emptyFile);
        return null;
      }
      await overwriteDefaultDB(fileBytes);
    } else {
      final String? path = pickedFile.path;
      if (path == null || path.isEmpty) {
        _showImportFailure(context, DatabaseRestoreError.malformed);
        return null;
      }
      Uint8List fileBytes;
      try {
        fileBytes = await File(path).readAsBytes();
      } catch (_) {
        _showImportFailure(context, DatabaseRestoreError.malformed);
        return null;
      }
      final restoreResult = await restoreNativeDatabase(
        fileBytes,
        beforeCommit: localOnlyAndroid ? null : cancelAndPreventSyncOperation,
      );
      if (!restoreResult.ok) {
        _showImportFailure(context, restoreResult.failure);
        return restoreResult;
      }
    }

    try {
      await resetLanguageToSystem(context);
    } catch (_) {}
    if (localOnlyAndroid) return const DatabaseRestoreResult.success();
    try {
      await updateSettings("databaseJustImported", true,
          pagesNeedingRefresh: [], updateGlobalState: false);
    } catch (_) {}
    return const DatabaseRestoreResult.success();
  } catch (_) {
    _showImportFailure(context, DatabaseRestoreError.commitFailed);
    return null;
  }
}

Future importDB(BuildContext context, {ignoreOverwriteWarning = false}) async {
  dynamic result = ignoreOverwriteWarning == true
      ? true
      : await openPopup(
          context,
          icon: appStateSettings["outlinedIcons"]
              ? Icons.warning_outlined
              : Icons.warning_rounded,
          title: "data-overwrite-warning".tr(),
          description: "data-overwrite-warning-description".tr(),
          onCancel: () {
            popRoute(context, false);
          },
          onCancelLabel: "cancel".tr(),
          onSubmit: () {
            popRoute(context, true);
          },
          onSubmitLabel: "ok".tr(),
        );
  if (result == true) {
    await openPopup(
      context,
      icon: appStateSettings["outlinedIcons"]
          ? Icons.file_open_outlined
          : Icons.file_open_rounded,
      title: "select-backup-file".tr(),
      description: "select-backup-file-description".tr(),
      onSubmit: () {
        popRoute(context);
      },
      onSubmitLabel: "ok".tr(),
    );
    await openLoadingPopupTryCatch(
      () async {
        return await importDBFileFromDevice(context);
      },
      onSuccess: (result) {
        if (result?.ok == true) {
          restartAppPopup(
            context,
            description: kIsWeb
                ? "refresh-required-to-load-backup".tr()
                : "restart-required-to-load-backup".tr(),
          );
        } else if (result?.requiresRestart == true) {
          restartAppPopup(
            context,
            description: "backup-restore-failed".tr(),
          );
        }
      },
    );
  }
}

class ImportDB extends StatelessWidget {
  const ImportDB({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainer(
      onTap: () async {
        await importDB(context);
      },
      title: "import-data-file".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.download_outlined
          : Icons.download_rounded,
    );
  }
}
