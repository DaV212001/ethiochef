import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../services/api_client.dart';
import '../services/offline_action_queue.dart';

/// Non-intrusive banner displayed when [ApiClient.instance.isOffline] is true,
/// showing pending queued action count and a quick retry trigger.
class OfflineStatusBanner extends StatelessWidget {
  const OfflineStatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ApiClient.instance.isOffline,
      builder: (context, isOffline, _) {
        return AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          child: !isOffline
              ? const SizedBox.shrink()
              : Material(
                  color: const Color(0xFF323232),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            color: Colors.amberAccent,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ValueListenableBuilder<int>(
                              valueListenable:
                                  OfflineActionQueue.instance.pendingCount,
                              builder: (context, pending, _) {
                                final suffix = pending > 0
                                    ? ' • $pending pending'
                                    : '';
                                return Text(
                                  'Offline — showing saved recipes$suffix',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                );
                              },
                            ),
                          ),
                          InkWell(
                            onTap: () {
                              if (Get.isRegistered<HomeController>()) {
                                Get.find<HomeController>().fetchHomeData(
                                  refresh: true,
                                );
                              }
                              OfflineActionQueue.instance.flush();
                            },
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Text(
                                'Retry',
                                style: TextStyle(
                                  color: Colors.amberAccent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
