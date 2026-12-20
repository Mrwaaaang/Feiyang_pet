/// 语义化表情：与具体渲染后端解耦（WebP 映射为姿态，Live2D 映射为 .exp3.json）。
enum PetExpression { neutral, happy, wink, angry, shocked, cool, sleepy }

/// 语义化动作：与具体渲染后端解耦（WebP 映射为姿态+微动效，Live2D 映射为 .motion3.json）。
enum PetMotion { idle, wave, nod, thumbsUp, salute, sipCoffee, bounce, shake }

/// 演出优先级：仅同级或更高级别可打断当前正在播放的演出。
enum PetPriority { ambient, interaction, system, critical }

/// 规则触发频次策略。
enum TriggerScope {
  /// 内存冷却，冷却结束后可再次触发。
  cooldown,

  /// 本次应用会话内最多触发一次。
  oncePerSession,

  /// 每天最多触发一次，通过持久化记忆跨重启防复读。
  oncePerDay,
}

/// 演出中的单拍：可同时指定台词、语义表情、语义动作与停留时长。
class PetBeat {
  const PetBeat({
    this.text,
    this.expression,
    this.motion,
    this.duration = const Duration(seconds: 4),
  });

  final String? text;
  final PetExpression? expression;
  final PetMotion? motion;
  final Duration duration;
}

/// 一段完整演出（支持单拍或多拍连续推进）。
class PetPerformance {
  const PetPerformance({
    required this.id,
    required this.beats,
    this.priority = PetPriority.interaction,
    this.highlight = false,
    this.allowWhenSilent = false,
  });

  final String id;
  final List<PetBeat> beats;
  final PetPriority priority;

  /// 是否使用强调色边框高亮（如上课提醒、文件暂存成功）。
  final bool highlight;

  /// 为 true 时，即便用户设置了「关闭说话」，仍允许展示必要反馈。
  final bool allowWhenSilent;
}
