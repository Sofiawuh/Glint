# 翻译工作台固定浅色外观一致性实施计划

> 设计依据：[spec.md](spec.md)
> 状态：已完成

## 1. 建立独立红灯契约

- 由全新上下文的独立测试 Agent 只依据规格编写外观契约，不修改生产代码。
- 在 `.darkAqua` 绘制上下文中创建真实 `TranslationWorkspaceView`，再挂载到 `.aqua` 窗口。
- 验证根背景、原文卡片、译文卡片、正文区域和底栏均为浅色表面，卡片边框可分辨。
- 验证排版、润色、朗读与复制控制仍存在并保留可访问性标签。
- 先运行当前实现并记录黑色卡片红灯。

## 2. 统一固定浅色颜色策略

- 为翻译工作台定义单一的固定浅色 Layer 颜色解析入口。
- 动态 AppKit 颜色如需进入 `CALayer`，必须在 `.aqua` 外观上下文中解析后再转换为 `CGColor`。
- 根背景、两张卡片、卡片边框和底栏通过同一同步函数更新。
- 不硬编码覆盖原生按钮、弹出菜单或 SF Symbols 的正常、按压和禁用前景色。

## 3. 接入外观生命周期

- 在工作台完成视图构建后应用一次颜色。
- 在工作台加入窗口后重新同步颜色。
- 在 `viewDidChangeEffectiveAppearance()` 后重新同步颜色。
- 同步操作保持幂等，不改变子视图数量、正文、按钮状态、frame 或滚动位置。

## 4. 回归与视觉验收

- 将新增外观契约从红灯修复到绿灯。
- 运行现有翻译工作台 presentation、controls、frame ownership 和 layout policy 契约。
- 执行 `arm64` 与 `x86_64` 类型检查。
- 用完全虚构内容运行隔离翻译 UI smoke，在深色宿主创建条件下确认暖白卡片和按钮可见。
- 更新架构活文档、CHANGELOG、规格和计划状态。

## 5. 构建、安装与发布

- 使用 `Glint Self Signed` 构建 Universal `Glint.app` 和 `Glint.dmg`。
- 停止当前 Glint，备份并安全替换 `/Applications/Glint.app`。
- 验证签名、Bundle ID、`arm64 + x86_64` 架构和进程启动。
- 推送功能分支，创建 GitHub PR，并使用 merge commit 合并 `main`；不 squash、不 rebase，保留功能分支。
