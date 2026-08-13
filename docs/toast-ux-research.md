# ToastKit 反馈形态与社区需求调研

> 调研日期：2026-08-13。GitHub 星标和仓库状态会持续变化，文中的数字只代表调研当日快照。

## 结论

ToastKit 不应把所有反馈都包装成“自动消失的顶部 Toast”。更清晰的产品模型是：

1. **Status Toast**：无操作、短暂、低打扰，用于“已复制”“已保存”等可在界面中再次确认的结果。
2. **Action Snackbar**：包含至多一个主要操作，例如撤销、重试、查看；默认展示更久，按下、悬停或拖拽时暂停。
3. **Notification Banner**：内容较长或需要后续处理；可以展开、固定、显式关闭，状态解决前可持续存在。

表单字段错误、局部加载失败优先使用 **Inline status**；阻塞性任务优先使用 **Progress HUD**；不可恢复错误或必须决策的情况使用 **Alert / Sheet**；App 不在前台时使用 **System notification**。

## 官方规范

### 时间与可访问性

WCAG 是 Web 内容可访问性标准；ToastKit 将其中对限时内容、状态消息和 hover/focus 内容的要求作为原生 App 设计基线，并不据此宣称已完成 WCAG 合规认证。

- [WCAG 2.2.1 Timing Adjustable](https://www.w3.org/WAI/WCAG22/Understanding/timing-adjustable.html) 直接以 5 秒 Toast 为例：只有当相同信息能从其他位置再次获得时，短时自动消失才不会构成时间限制。若 Toast 是获取信息或操作的唯一入口，就应允许关闭、调整或延长时限。
- [WCAG 4.1.3 Status Messages](https://www.w3.org/WAI/WCAG22/Understanding/status-messages.html) 要求状态变化可被辅助技术感知，但不应为播报而强行移动焦点。
- [WCAG 1.4.13 Content on Hover or Focus](https://www.w3.org/WAI/WCAG22/Understanding/content-on-hover-or-focus.html) 要求 hover/focus 触发的附加内容可关闭、可悬停并保持可见。
- [SwiftUI accessibilityAction](https://developer.apple.com/documentation/swiftui/view/accessibilityaction%28named%3A_%3A%29) 可为展开、固定等手势提供辅助技术可调用的等价操作。
- [SwiftUI Reduce Motion](https://developer.apple.com/documentation/swiftui/environmentvalues/accessibilityreducemotion) 要求启用减少动态效果时避免大幅度和三维空间动画。

### Snackbar 与通知式交互

- [Material Snackbar](https://m2.material.io/components/snackbars) 将 Snackbar 定义为位于底部、低优先级、一次只显示一个的短暂反馈；可包含一个文本操作，典型场景是 Undo 或 Retry。核心功能不能只通过 Snackbar 操作进入。
- [Android Snackbar API](https://developer.android.com/reference/com/google/android/material/snackbar/Snackbar) 提供短时、长时和无限期生命周期，并支持操作、滑动和手动关闭。
- [Apple Notifications HIG](https://developer.apple.com/design/human-interface-guidelines/notifications/) 要求通知简洁、避免敏感内容，并允许提供对当前上下文有价值的快捷操作。
- [Apple Support：触摸并按住通知](https://support.apple.com/en-us/108781) 说明系统通知可通过长按查看完整内容并执行快捷操作。ToastKit 可以借鉴这种“摘要 → 展开”模型，但它不是 Apple 定义的标准 in-app Toast 行为。

## GitHub 项目与需求信号

| 项目 | 2026-08-13 快照 | 值得借鉴 | 不直接照搬 |
| --- | ---: | --- | --- |
| [SwiftMessages](https://github.com/SwiftKickMobile/SwiftMessages) | 约 7.6k stars | 顶部/底部/居中、永久显示、队列、操作、VoiceOver、键盘避让 | UIKit/Nib 与全局 presenter 较重 |
| [PopupView](https://github.com/exyte/PopupView) | 约 4.1k stars | 九个位置、方向动画、拖拽关闭、Window 不抢 key 的明确选项 | 通用 Popup API 太宽；Window 模式有 SwiftUI 状态限制 |
| [Mijick Popups](https://github.com/Mijick/Popups) | 约 1.8k stars | 三位置、堆叠、手势、多窗口、Swift 6 | 完整 Popup 框架超出 ToastKit 的轻量边界 |
| [AlertToast](https://github.com/elai950/AlertToast) | 约 2.4k stars | 简单 API、顶部 HUD、底部 Banner、0 秒持久显示 | 社区仍在请求任意 View、Dynamic Type 与层级修复 |
| [SPIndicator](https://github.com/ivanvorobei/SPIndicator) | 约 770 stars | 顶部/底部、拖拽、触感反馈 | 项目更新较慢，交互与无障碍契约较弱 |
| [Sonner](https://github.com/emilkowalski/sonner) | 约 12.8k stars | Action/Promise Toast、六位置、折叠堆栈与可见数量 | Web 实现只适合借鉴状态模型 |

以下 issue 用来说明真实开发者遇到的方向与风险；除特别注明外，单个低互动 issue 只作为定性信号，不代表整个社区的需求规模：

- [Radix Toast #2132](https://github.com/radix-ui/primitives/issues/2132)：一个已有较多 reaction、但最终以 not planned 关闭的可配置位置请求，说明 placement 是高关注需求信号，而不是单一视觉偏好。
- [AlertToast #84](https://github.com/elai950/AlertToast/issues/84)：用户询问能否脱离 `NavigationView`、在任意视图层级呈现，反映出全局层级与可靠展示需求。
- [Mijick Popups #194](https://github.com/Mijick/Popups/issues/194)：用户要求多个 Popup 排队，说明 burst 场景不能只靠 replace。
- [Mijick Popups #186](https://github.com/Mijick/Popups/issues/186)：模态 Popup 背后的内容仍被 VoiceOver 访问，说明“看起来模态”不等于辅助功能语义正确。
- [Mijick Popups #207](https://github.com/Mijick/Popups/issues/207)：独立 Window 会意外拦截背景触摸，验证了非模态点击穿透和 key-window 策略属于可靠性要求。
- [W3C WCAG #1814](https://github.com/w3c/wcag/issues/1814)：社区讨论指出过快消失的信息和限时关键操作会造成可访问性问题，并提出通知列表或 pin 能力。

## 场景选择矩阵

| 场景 | 推荐形态 | 操作 | 生命周期 |
| --- | --- | --- | --- |
| 已复制、已保存 | Status Toast | 无 | 短时；结果可从页面确认 |
| 删除后的撤销、请求失败后的重试 | Action Snackbar | 一个主要操作 | 延长；交互时暂停 |
| 离线、同步失败、账户异常 | Notification Banner | 当前内建能力一个操作；未来专用 Banner 可扩展 | 状态解决或手动关闭 |
| 表单错误、局部加载失败 | Inline status | 就地修正/重试 | 随关联状态存在 |
| 导入、导出、同步任务 | Progress HUD / inline progress | Cancel / Pause | 任务完成后消失 |
| 不可恢复错误、危险决策 | Alert | 明确选择 | 用户处理后消失 |
| 多步骤处理或详细信息 | Sheet | 多控件 | 完成或取消后消失 |
| App 不在前台的及时信息 | System notification | 系统快捷操作 | 由系统和用户管理 |

## 产品与 API 决策

首个交互里程碑采用可加不破坏的公开类型：

- `ToastPlacement`: `.top` / `.bottom`
- `ToastLifetime`: `.automatic` / `.seconds(...)` / `.untilDismissed`
- `ToastInteraction`: `.standard` / `.expandable`
- `ToastAction`: 一个短标题、执行闭包、执行后是否关闭
- `ToastPresentationOptions`: 聚合位置、生命周期、交互和模态策略

约束：

- 现有 `show(... duration:isModal:)` 保持兼容；有效值继续表示调用方指定的时长，非法值回退到三秒，过大值按安全上限截断。
- 新 options API 的 `.automatic` 对普通状态使用短时展示，对操作型 Snackbar 使用更长时长，对 loading 使用持久生命周期。
- 每条内建 Toast/当前通知式 Banner 最多一个主要操作。需要多个操作时，应使用 custom content，或改用未来专用 Banner、Popover、Alert 或 Sheet。
- `.expandable` 同时提供长按与显式按钮；展开会暂停计时并固定。有自动计时器时用户可以恢复计时，所有展开内容都能立即关闭。
- 顶部 Toast 向上进入/退出，底部 Snackbar 向下进入/退出；Reduce Motion 下统一退化为淡入淡出。
- 操作与旧退场任务都必须绑定 presentation ID，避免操作闭包展示新 Toast 后又误关新内容。

## 分阶段路线

### Milestone 2（本次实施）

1. 顶部/底部 placement 与方向一致的动画、拖拽。
2. 单一 action button 与 action-safe dismissal。
3. automatic / seconds / untilDismissed 生命周期。
4. 按住和 hover 暂停；长按或显式按钮展开并固定。
5. 展开详情、恢复自动关闭、显式关闭、无障碍 action。
6. Demo、README、纯策略测试与双平台真实构建/交互验证。

### Milestone 3

1. `replaceSameID`、`enqueue`、`stack(maxVisible:)` 与优先级。
2. 每个 scene/window 独立 presenter、队列和计时器。
3. anchored placement、键盘/Tab Bar 自动避让。
4. Dynamic Type、VoiceOver、Full Keyboard Access 自动化矩阵。

### Milestone 4

1. 状态绑定、可排队并带通知历史/收件箱的专用持久 Banner。
2. Inline status 和 Progress HUD 适配器。
3. App Extension 安全的纯 View Core target。
