import 'dart:math';

import '../mascot/mascot_config.dart';

/// 桌宠台词库。
///
/// 与云上飞扬内的台词不同：这里不涉及工单、报修、校园事务，
/// 只围绕「写代码、久坐、熬夜、卡住、休息」这些桌面场景。
///
/// 两种人格各 65 句，按 10 个场景分组；混合人格随机取其一，关闭人格不出声。
enum PetMoment {
  morning,
  noon,
  afternoon,
  evening,
  night,
  tap,
  drag,
  focusStart,
  focusDone,
  breakTime,
}

abstract final class PetLines {
  static final Random _random = Random();

  static String? pick(PetMoment moment, MascotTone tone) {
    final pool = switch (tone) {
      MascotTone.cold => _cold[moment],
      MascotTone.lively => _lively[moment],
      MascotTone.mixed => _random.nextBool() ? _cold[moment] : _lively[moment],
      MascotTone.silent => null,
    };
    if (pool == null || pool.isEmpty) return null;
    return pool[_random.nextInt(pool.length)];
  }

  /// 按语境过滤日常闲聊台词，避免白天说「不许熬夜」或刚启动就提示「坐了一小时」。
  static String? pickTap(
    MascotTone tone, {
    required DateTime now,
    int activeMinutes = 0,
    Random? random,
  }) {
    final rng = random ?? _random;
    final pool = switch (tone) {
      MascotTone.cold => _cold[PetMoment.tap],
      MascotTone.lively => _lively[PetMoment.tap],
      MascotTone.mixed =>
        rng.nextBool() ? _cold[PetMoment.tap] : _lively[PetMoment.tap],
      MascotTone.silent => null,
    };
    if (pool == null || pool.isEmpty) return null;

    final isLate = now.hour >= 23 || now.hour < 5;
    final isLateTap = now.hour >= 22 || now.hour < 5;
    final filtered = pool
        .where((line) {
          if (!isLateTap && _isLateNightLine(line)) return false;
          if (!isLate && _isDeepSleepTapLine(line)) return false;
          if (activeMinutes < 45 && _isLongSitLine(line)) return false;
          return true;
        })
        .toList(growable: false);
    final candidates = filtered.isNotEmpty ? filtered : pool;
    return candidates[rng.nextInt(candidates.length)];
  }

  static bool _isLateNightLine(String line) =>
      line.contains('这个点还没睡') ||
      line.contains('这个点还在写') ||
      line.contains('十点就收工') ||
      line.contains('不许熬夜') ||
      line.contains('你需要睡觉');

  static bool _isDeepSleepTapLine(String line) =>
      line.contains('现在几点，自己看') || line.contains('打了个哈欠');

  static bool _isLongSitLine(String line) =>
      line.contains('一小时了') || line.contains('五十分钟啦');

  /// 按小时给出开场问候的时段。
  static PetMoment greetingForHour(int hour) {
    if (hour >= 5 && hour < 11) return PetMoment.morning;
    if (hour >= 11 && hour < 14) return PetMoment.noon;
    if (hour >= 14 && hour < 18) return PetMoment.afternoon;
    if (hour >= 18 && hour < 23) return PetMoment.evening;
    return PetMoment.night;
  }

  static const Map<PetMoment, List<String>> _cold = {
    PetMoment.morning: [
      '早。先做最难的那件。',
      '醒了就起来，别躺着刷手机。',
      '上午脑子最清楚，别浪费。',
      '今天想做完什么，先说出来。',
    ],
    PetMoment.noon: [
      '吃饭。',
      '别边吃边看屏幕。',
      '午睡二十分钟，够了。',
      '吃完再改代码。',
    ],
    PetMoment.afternoon: [
      '下午容易犯困，先喝口水。',
      '最容易走神的时段，把任务拆小点。',
      '坐姿摆正，离晚饭还有一阵。',
      '卡住就站起来活动两分钟。',
    ],
    PetMoment.evening: [
      '今天辛苦了，晚饭别拖太晚。',
      '晚间时段，注意护眼。',
      '收尾阶段，别硬撑着改大逻辑。',
      '天黑了，记得留点精力给明天。',
    ],
    PetMoment.night: [
      '这个点还不睡？',
      '明天的事明天再说。',
      '你现在写的东西，明早第一件事就是删掉。',
      '关灯。睡觉。',
      '熬夜不会让你变强，只会让你变慢。',
    ],
    PetMoment.tap: [
      '别戳了，我在这儿。',
      '有事说事。',
      '你刚才那行，我没看懂。',
      '屏幕太亮了。',
      '坐直。',
      '咖啡凉了。',
      '这个点还没睡？',
      '你不是说十点就收工吗。',
      '又在改同一个地方。',
      '保存了吗。',
      '别硬撑，眼睛会先罢工。',
      '我不管你写什么，姿势先摆正。',
      '一小时了，起来。',
      '键盘不是用来砸的。',
      '卡住就离开屏幕五分钟。',
      '你以为你在思考，其实你在发呆。',
      '喝完这杯就休息。',
      '再改下去也不会更好。',
      '我看你很久没喝水了。',
      '现在几点，自己看。',
      '你不需要我夸你，你需要睡觉。',
      '别把 deadline 当闹钟。',
      '代码会跑，你不会。',
      '想不出来就先记下来。',
      '我在，不代表你可以不动。',
      '手腕抬高一点。',
      '你有没有发现你一直在抖腿。',
      '如果你在等报错，不如先看日志。',
      '别问我，你心里有答案。',
      '休息不是奖励，是维护。',
    ],
    PetMoment.drag: [
      '放我下来。',
      '轻点。',
      '你搬我干嘛。',
      '这个位置也行，随你。',
    ],
    PetMoment.focusStart: [
      '开始吧，我盯着。',
      '手放键盘上，别看手机。',
      '接下来这段时间，只有一件事。',
    ],
    PetMoment.focusDone: [
      '还行。休息。',
      '到点了，停手。',
      '做完就放下，别顺手再改一行。',
    ],
    PetMoment.breakTime: [
      '起来，别坐了。',
      '眼睛闭十秒。',
      '喝水。现在。',
      '走两步，不算浪费时间。',
    ],
  };

  static const Map<PetMoment, List<String>> _lively = {
    PetMoment.morning: [
      '早上好！今天也一起加油吧～',
      '早安！先喝口水再开工。',
      '今天的你，比昨天厉害一点点。',
      '太阳出来了，别赖床啦！',
    ],
    PetMoment.noon: [
      '午饭时间到！别拖了～',
      '吃饭的时候把手机放下嘛。',
      '吃饱了才有力气改 bug。',
      '趴二十分钟，下午更清醒哦。',
    ],
    PetMoment.afternoon: [
      '下午好！先喝口水提提神～',
      '困了的话就伸个懒腰再继续吧。',
      '今天进度怎么样？先搞定眼前这一小块！',
      '窗外光线不错，偶尔抬头看两秒哦。',
    ],
    PetMoment.evening: [
      '忙完这一块，就去吃晚饭吧！',
      '天黑了，今天辛苦了～',
      '晚上的效率会变低，别硬撑。',
      '晚间也别忘眨眼和喝水哦～',
    ],
    PetMoment.night: [
      '这么晚了还不睡吗？',
      '快去睡觉！明天再写也来得及。',
      '熬夜会变丑的，真的。',
      '我可以陪你，但你的眼睛需要休息。',
      '晚安啦，明天见～',
    ],
    PetMoment.tap: [
      '戳我一下也没用，代码还是要自己写。',
      '来啦来啦，需要陪伴吗？',
      '这行我看懂了……大概！',
      '喝口水吧，就现在！',
      '站起来伸个懒腰，我数三下～',
      '你已经坐了五十分钟啦。',
      '写完这段就去吃点东西，好不好？',
      '不许熬夜！……好吧，最多半小时。',
      '这个 bug 不是你的错，是它的错。',
      '加油加油，快到头了！',
      '我把咖啡给你温好了（并没有）。',
      '休息一下嘛，我陪你发呆。',
      '屏幕这么亮，眼睛要抗议了。',
      '你今天已经很努力了。',
      '慢慢来，不着急。',
      '要不要先跑一遍再说？',
      '我刚刚好像看到你打了个哈欠。',
      '起来走两步，就两步。',
      '别皱眉，会留印子的！',
      '我相信你！……真的。',
      '写累了就看看窗外。',
      '这个点还在写，有点厉害哦。',
      '我在这儿，不许放弃。',
      '先保存！先保存！先保存！',
      '好啦好啦，最后一段，然后休息。',
      '要不要放点音乐？',
      '肩膀放松，别耸那么高。',
      '你在纠结的话，先写个最丑的版本。',
      '记得眨眼！',
      '做完这件事，就奖励自己一下～',
    ],
    PetMoment.drag: [
      '呀，要被搬走啦！',
      '轻一点轻一点～',
      '这个位置视野不错！',
      '放这儿也可以哦。',
    ],
    PetMoment.focusStart: [
      '专注模式开始！我安静陪着你。',
      '开始啦！先做一小块就好。',
      '这轮结束我会叫你休息的～',
    ],
    PetMoment.focusDone: [
      '完成啦！起来动一动～',
      '时间到！说好的休息呢？',
      '好棒！现在立刻离开椅子。',
    ],
    PetMoment.breakTime: [
      '休息时间到～站起来！',
      '喝水喝水喝水！',
      '看看远处，让眼睛放松一下。',
      '伸个懒腰，我陪你。',
    ],
  };
}
