import 'package:cuc_page/core/sync/contracts.dart';
import 'package:material_ui/material_ui.dart';

IconData serviceIcon(SchoolService service) => switch (service) {
  SchoolService.rooms => Icons.meeting_room_outlined,
  SchoolService.labs => Icons.science_outlined,
  SchoolService.card => Icons.credit_card_rounded,
  SchoolService.grades => Icons.school_outlined,
  SchoolService.venues => Icons.video_camera_back_outlined,
};
