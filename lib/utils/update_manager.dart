import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/constants.dart';
import '../widgets/update_card.dart';

class UpdateManager {
  static final int statusNoUpdate = 0;
  static final int statusUpdate = 1;
  static final int statusRequiredUpdate = 2;
  static bool popUpShowed = false;
  late String url = "";

  Future<int> checkForUpdate() async {
    try {
      PackageInfo packageInfo = await PackageInfo.fromPlatform();
      print('version: ' + packageInfo.version);
      final response = await http
          .get(Uri.parse('${Constants.url}/user/app-version'))
          .timeout(const Duration(seconds: 10));
      print(response.body);
      print(response.statusCode);
      if (response.statusCode != 200) {
        return statusNoUpdate;
      }
      final decoded = json.decode(response.body);
      final jsonData = decoded is Map ? decoded["data"] : null;
      if (jsonData is! Map) {
        return statusNoUpdate;
      }
      print(jsonData);

      final updateInfoJson = {
        'latest_version_android': jsonData["latest_version_android"],
        'minimum_version_android': jsonData["minimum_version_android"],
        "update_link_android":
            "https://play.google.com/store/apps/details?id=com.peacetechnology.ethiochef",
        'latest_version_ios': jsonData["latest_version_ios"],
        'minimum_version_ios': jsonData["minimum_version_ios"],
        "update_link_ios": "",
      };

      print(updateInfoJson.toString());

      String platform = "";
      if (Platform.isAndroid) {
        platform = "android";
        url = (updateInfoJson["update_link_android"] ?? "").toString();
      } else if (Platform.isIOS) {
        platform = "ios";
        url = (updateInfoJson["update_link_ios"] ?? "").toString();
      } else {
        return statusNoUpdate;
      }

      // Skip prompting if no valid store URL is configured for this platform
      final parsedUri = Uri.tryParse(url);
      if (url.isEmpty ||
          parsedUri == null ||
          (parsedUri.scheme != 'http' && parsedUri.scheme != 'https')) {
        return statusNoUpdate;
      }

      String installedVersion = packageInfo.version;
      String latestVersion =
          (updateInfoJson['latest_version_$platform'] ?? '').toString();
      String minimumVersion =
          (updateInfoJson['minimum_version_$platform'] ?? '').toString();
      print("installedVersion $installedVersion");
      print("latestVersion $latestVersion");
      print("minimumVersion $minimumVersion");
      if (installedVersion == latestVersion) {
        return statusNoUpdate;
      } else if (isVersionNewer(installedVersion, minimumVersion)) {
        return statusRequiredUpdate;
      } else if (isVersionNewer(installedVersion, latestVersion)) {
        return statusUpdate;
      }
    } catch (e) {
      debugPrint('⚠️ [UpdateManager] Version check skipped: $e');
      return statusNoUpdate;
    }
    return statusNoUpdate;
  }

  String updateUrl() {
    return url;
  }

  void showUpdateDialog(BuildContext context) async {
    if (popUpShowed) {
      return;
    }
    try {
      int updateStatus = await checkForUpdate();
      if (updateStatus == statusNoUpdate || !context.mounted) {
        return;
      }
      bool requiredUpdate = updateStatus == statusRequiredUpdate;
      print("requiredUpdate $requiredUpdate");
      popUpShowed = true;
      showDialog(
        context: context,
        barrierDismissible: !requiredUpdate,
        builder: (context) {
          return WillPopScope(
            onWillPop: () async {
              if (requiredUpdate) {
                SystemNavigator.pop();
              }
              return !requiredUpdate;
            },
            child: Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20.r),
              ),
              backgroundColor: Theme.of(context).cardColor,
              child: UpdateCard(
                isRequired: requiredUpdate,
                uri: Uri.parse(url),
              ),
            ),
          );
        },
      );
    } catch (e) {
      debugPrint('⚠️ [UpdateManager] showUpdateDialog failed: $e');
    }
  }

  bool isVersionNewer(String currentVersion, String newVersion) {
    final currentParts = _parseVersionParts(currentVersion);
    final newerParts = _parseVersionParts(newVersion);
    if (currentParts == null || newerParts == null) {
      return false;
    }

    // Compare version components
    for (int i = 0; i < currentParts.length && i < newerParts.length; i++) {
      if (currentParts[i] < newerParts[i]) {
        return true; // Second version is newer
      } else if (currentParts[i] > newerParts[i]) {
        return false; // Second version is not newer
      }
    }
    return currentParts.length < newerParts.length;
  }

  List<int>? _parseVersionParts(String raw) {
    final cleaned = raw.trim().split('+').first.split('-').first;
    if (cleaned.isEmpty) return null;
    final segments = cleaned.split('.');
    final parsed = <int>[];
    for (final s in segments) {
      final value = int.tryParse(s);
      if (value == null) return null;
      parsed.add(value);
    }
    return parsed;
  }

  Future<void> _launchUrl() async {
    String url =
        "https://play.google.com/store/apps/details?id=com.peacetechnology.ethiochef";
    if (!await launchUrl(Uri.parse(url))) {
      throw Exception('Could not launch $url');
    }
  }
}
