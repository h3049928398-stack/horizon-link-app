import 'package:flutter/material.dart';

import '../services/announcement_service.dart';
import '../widgets/android_material_controls.dart';
import '../widgets/announcement_dialog.dart';
import '../widgets/ios_options.dart';

class AnnouncementsPage extends StatelessWidget {
  const AnnouncementsPage({
    super.key,
    required this.service,
    this.english = false,
  });
  final AnnouncementService service;
  final bool english;
  String copy(String zh, String en) => english ? en : zh;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(copy('公告栏', 'Announcements'))),
    body: AnimatedBuilder(
      animation: service,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            copy(
              '每次打开应用检查公告。已阅读不再提示只对当前公告生效，更新后会再次提示。',
              'Announcements are checked each time you open the app. Dismissing a read announcement applies only to that revision. Updates will appear again.',
            ),
          ),
          const SizedBox(height: 24),
          if (service.checking)
            Center(
              child: usesAndroidMaterial
                  ? Semantics(
                      label: copy('正在加载', 'Loading'),
                      child: const AndroidMaterialProgress(size: 36),
                    )
                  : const CircularProgressIndicator(),
            )
          else if (service.failed)
            Text(
              copy(
                '暂时无法检查公告，保留上次有效内容。',
                'Could not check announcements. Last valid content is kept.',
              ),
            ),
          if (service.content?.enabled == true)
            ListTile(
              title: Text(service.content!.heading(english)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showAnnouncement(
                context,
                service,
                service.content!,
                english: english,
              ),
            )
          else if (!service.checking)
            Text(copy('暂无公告', 'No announcements')),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: service.checking
                ? null
                : () => service.open(automatic: false),
            icon: const Icon(Icons.refresh),
            label: Text(copy('检查公告', 'Check announcements')),
          ).forChoice(context, false, copy('检查公告', 'Check announcements')),
        ],
      ),
    ),
  );
}
