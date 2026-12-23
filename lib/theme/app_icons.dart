import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Icons;
import 'app_theme.dart';

/// The icons used across the app, by meaning.
abstract final class AppIcons {
  static const focus = CupertinoIcons.timer;
  static const schedule = CupertinoIcons.calendar;
  static const block = CupertinoIcons.nosign;
  static const settings = CupertinoIcons.gear_alt_fill;

  static const alwaysOn = CupertinoIcons.infinite;
  static const wholePhone = CupertinoIcons.device_phone_portrait;
  static const phone = CupertinoIcons.phone_fill;
  static const allowed = CupertinoIcons.checkmark_shield_fill;
  static const adult = CupertinoIcons.hand_raised_fill;
  static const hourglass = CupertinoIcons.hourglass;
  static const clock = CupertinoIcons.clock_fill;
  static const alarm = CupertinoIcons.alarm_fill;

  static const unlocked = CupertinoIcons.lock_open_fill;
  static const locked = CupertinoIcons.lock_fill;
  static const typing = CupertinoIcons.keyboard;
  static const password = Icons.key_rounded;
  static const guard = CupertinoIcons.lock_shield_fill;

  static const music = CupertinoIcons.music_note_2;
  static const playlist = CupertinoIcons.music_note_list;
  static const shuffle = CupertinoIcons.shuffle;
  static const play = CupertinoIcons.play_fill;
  static const stop = CupertinoIcons.stop_fill;
  static const file = CupertinoIcons.doc_fill;
  static const folder = CupertinoIcons.folder_fill;

  static const accessibility = CupertinoIcons.person_fill;
  static const overlay = CupertinoIcons.square_stack_fill;
  static const usage = CupertinoIcons.chart_pie_fill;
  static const battery = CupertinoIcons.battery_100;
  static const help = CupertinoIcons.question;
  static const warning = CupertinoIcons.exclamationmark;

  static const counter = CupertinoIcons.number;
  static const message = CupertinoIcons.text_bubble_fill;
  static const export = CupertinoIcons.arrow_up_doc_fill;
  static const import = CupertinoIcons.arrow_down_doc_fill;

  static const add = CupertinoIcons.add;
  static const remove = CupertinoIcons.xmark;
  static const delete = CupertinoIcons.trash;
  static const check = CupertinoIcons.checkmark_alt;
  static const next = CupertinoIcons.chevron_forward;
  static const choose = CupertinoIcons.chevron_up_chevron_down;
  static const search = CupertinoIcons.search;
}

/// One colour per meaning: blue = time, red = blocking and deleting,
/// indigo = locks, pink = sound, green = on or allowed, orange = attention.
final _tints = {
  AppIcons.focus: AppColors.blue,
  AppIcons.hourglass: AppColors.blue,
  AppIcons.clock: AppColors.blue,
  AppIcons.block: AppColors.red,
  AppIcons.alwaysOn: AppColors.red,
  AppIcons.wholePhone: AppColors.red,
  AppIcons.phone: AppColors.green,
  AppIcons.allowed: AppColors.green,
  AppIcons.adult: AppColors.red,
  AppIcons.delete: AppColors.red,
  AppIcons.unlocked: AppColors.indigo,
  AppIcons.locked: AppColors.indigo,
  AppIcons.typing: AppColors.indigo,
  AppIcons.password: AppColors.indigo,
  AppIcons.guard: AppColors.indigo,
  AppIcons.alarm: AppColors.pink,
  AppIcons.music: AppColors.pink,
  AppIcons.playlist: AppColors.pink,
  AppIcons.shuffle: AppColors.pink,
  AppIcons.play: AppColors.pink,
  AppIcons.file: AppColors.pink,
  AppIcons.folder: AppColors.pink,
  AppIcons.battery: AppColors.green,
  AppIcons.usage: AppColors.green,
  AppIcons.accessibility: AppColors.blue,
  AppIcons.overlay: AppColors.indigo,
  AppIcons.help: AppColors.orange,
  AppIcons.warning: AppColors.orange,
  AppIcons.counter: AppColors.blue,
  AppIcons.message: AppColors.green,
  AppIcons.export: AppColors.blue,
  AppIcons.import: AppColors.blue,
};

/// A white icon on its colour, as in iOS Settings.
class IconTile extends StatelessWidget {
  final IconData icon;
  final double size;

  const IconTile(this.icon, {super.key, this.size = 34});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: _tints[icon] ?? AppColors.gray,
          borderRadius: BorderRadius.circular(size * 0.26),
        ),
        child: Icon(icon, size: size * 0.6, color: AppColors.surface),
      );
}
