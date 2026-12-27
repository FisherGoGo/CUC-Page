import 'package:cuc_page/core/format.dart';
import 'package:cuc_page/core/format/course_title.dart';
import 'package:cuc_page/features/courses/domain/course_book.dart';
import 'package:cuc_page/shared/campus_data.dart';
import 'package:cuc_page/shared/theme/visual.dart';
import 'package:cuc_page/shared/widgets/content.dart';
import 'package:cuc_page/shared/widgets/panel.dart';
import 'package:material_ui/material_ui.dart';

String fileInfo(LmsFile file) {
  String size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final unit = bytes < 1024 * 1024
        ? 1
        : bytes < 1024 * 1024 * 1024
        ? 2
        : 3;
    final value = bytes / (1 << (10 * unit));
    return "${value.toStringAsFixed(value >= 10 ? 0 : 1)} ${['B', 'KB', 'MB', 'GB'][unit]}";
  }

  return joined([
    if (file.size case final bytes?) size(bytes),
    if (file.downloadable == false) '不可下载',
  ]);
}

Widget _icon(BuildContext context, LmsFile file) {
  final (icon, ink) = switch (file.name.split('.').last.toLowerCase()) {
    'ppt' || 'pptx' => (Icons.slideshow_outlined, context.colorOf(4)),
    'pdf' => (Icons.picture_as_pdf_outlined, context.red),
    'doc' || 'docx' => (Icons.description_outlined, context.colorOf(0)),
    'xls' || 'xlsx' => (Icons.table_chart_outlined, context.colorOf(2)),
    'zip' || 'rar' || '7z' => (Icons.folder_zip_outlined, context.colorOf(1)),
    'jpg' || 'png' || 'jpeg' => (Icons.image_outlined, context.colorOf(2)),
    'mp4' || 'mov' => (Icons.movie_outlined, context.colorOf(0)),
    _ => (Icons.insert_drive_file_outlined, context.muted),
  };
  return Icon(icon, size: 22, color: ink);
}

class ActivityLink extends StatelessWidget {
  const ActivityLink({
    super.key,
    required this.data,
    required this.courseId,
    required this.activityId,
    required this.label,
  });
  final CampusData data;
  final String courseId, activityId, label;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
    onPressed: () async {
      try {
        await data.openActivity(courseId, activityId);
      } catch (_) {
        if (!context.mounted) return;
        showDetails(context, '畅课', '未能打开原页面', [
          const Text('请确认设备有可用的浏览器，并同步畅课后重试。'),
        ]);
      }
    },
    icon: const Icon(Icons.open_in_new_rounded, size: 18),
    label: Text(label),
  );
}

class AttachmentRow extends StatelessWidget {
  const AttachmentRow({super.key, required this.file});
  final LmsFile file;

  @override
  Widget build(BuildContext context) {
    final info = fileInfo(file);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _icon(context, file),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(file.name, style: style(15, weight: semi)),
                if (info.isNotEmpty)
                  Text(info, style: style(13, color: context.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showMaterial(
  BuildContext context,
  CampusData data,
  LmsCourse course,
  LmsFile file,
) => panel<void>(
  context,
  '课程资料',
  ListenableBuilder(
    listenable: data,
    builder: (ctx, _) {
      if (!data.catalog.contains(course)) {
        return emptyNote(ctx, '课程资料已更新，请重新选择。');
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(shortTitle(course.name), style: style(20, weight: bold)),
          if (file.section.isNotEmpty)
            Fact(Icons.folder_outlined, file.section),
          if (file.activity.isNotEmpty && file.activity != file.name)
            Fact(Icons.menu_book_outlined, file.activity),
          const Divider(height: 24),
          AttachmentRow(file: file),
          const SizedBox(height: 18),
          if (data.canUseLms && file.activityId != null)
            ActivityLink(
              data: data,
              courseId: course.id,
              activityId: file.activityId!,
              label: '在畅课打开资料页',
            ),
          gap,
          Text('本机仅保留目录。预览和下载权限以畅课原页为准。', style: style(13, color: ctx.muted)),
        ],
      );
    },
  ),
);

Future<void> showCourseFiles(
  BuildContext context,
  CampusData data,
  LmsCourse course,
) => panel<void>(
  context,
  '课程资料',
  ListenableBuilder(
    listenable: data,
    builder: (ctx, _) {
      final current = data.catalog
          .where(
            (c) =>
                c.id == course.id &&
                c.name == course.name &&
                c.term == course.term,
          )
          .firstOrNull;
      if (current == null) return emptyNote(ctx, '课程已更新，请返回课程列表。');
      return _Files(data, current);
    },
  ),
  scrollBody: false,
);

class _Files extends StatefulWidget {
  const _Files(this.data, this.course);
  final CampusData data;
  final LmsCourse course;
  @override
  State<_Files> createState() => _FilesState();
}

class _FilesState extends State<_Files> {
  final _query = TextEditingController();
  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final course = widget.course;
    final files = course.resources;
    if (files == null) return emptyNote(context, '资料目录暂不可用，请在账号与同步中刷新「本学期课程」。');
    if (files.isEmpty) return emptyNote(context, '这门课没有可见的资料附件。');
    final tokens = _query.text.toLowerCase().trim().split(RegExp(r'\s+'));
    final groups = <String, List<LmsFile>>{};
    for (final f in files) {
      final match = '${f.name} ${f.section} ${f.activity}'.toLowerCase();
      if (tokens.every(match.contains)) (groups[f.section] ??= []).add(f);
    }
    final rows = <Widget>[
      for (final group in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.only(top: 15, bottom: 3),
          child: Text(
            group.key.isEmpty ? '未分章节' : group.key,
            style: style(15, weight: bold),
          ),
        ),
        const Divider(),
        for (final f in group.value)
          summaryTile(
            context,
            _icon(context, f),
            f.name,
            joined([if (f.activity != f.name) f.activity, fileInfo(f)]),
            () => showMaterial(context, widget.data, course, f),
          ),
      ],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _query,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: '搜文件名、章节或活动',
            hintMaxLines: 1,
            suffixIcon: _query.text.isEmpty
                ? null
                : IconButton(
                    tooltip: '清空搜索',
                    onPressed: () => setState(_query.clear),
                    icon: const Icon(Icons.close),
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        Flexible(
          child: ListView(
            key: ValueKey(_query.text),
            shrinkWrap: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: rows.isEmpty ? [emptyNote(context, '这门课中没有匹配的资料')] : rows,
          ),
        ),
      ],
    );
  }
}
