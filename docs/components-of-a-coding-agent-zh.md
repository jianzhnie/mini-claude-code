# 编码智能体的核心组件

*作者：Sebastian Raschka*

> **译注：** 本文翻译自 [Components of a Coding Agent](https://magazine.sebastianraschka.com/p/components-of-a-coding-agent)，作者 Sebastian Raschka。翻译力求准确传达原文的技术含义，同时保持中文技术文献的表达习惯。部分专业术语在首次出现时附上英文原文以便对照。

---

<img src="https://substack-post-media.s3.amazonaws.com/public/images/c90147bc-4574-4b52-914f-8bda96620063_3467x2270.png" alt="图 1" style="zoom: 25%;" />

<p align="center"><em>图 1：Claude Code CLI、Codex CLI 和作者的 Mini Coding Agent，三者均为将 LLM 封装在智能体框架中的编码工具。</em></p>

在这篇文章中，我将探讨编码智能体（coding agents）和智能体框架（agent harnesses）的整体设计：它们是什么、如何运作，以及各个组成部分在实践中如何协同工作。我的《*Build a Large Language Model (From Scratch)*》和《*Build a Large Reasoning Model (From Scratch)*》两本书的读者经常问起关于智能体的问题，因此我认为撰写一篇可以随时引用的参考资料会很有帮助。

更广泛地说，智能体已成为一个重要话题，因为近期实用大语言模型（LLM）系统的许多进步不仅源于更强大的模型，还源于我们如何使用这些模型。在许多实际应用中，围绕模型的系统——例如工具使用（tool use）、上下文管理（context management）和记忆（memory）——与模型本身发挥着同等重要的作用。这也有助于解释为什么 Claude Code 或 Codex 等系统在编码任务上的表现，远比在普通聊天界面中使用相同模型要强大得多。

在本文中，我将介绍编码智能体的六个主要构建模块。

## LLM、推理模型与智能体

你可能已经熟悉 Claude Code 或 Codex CLI，但为了铺垫背景，它们本质上是将 LLM 封装在应用层中的智能体编码工具——即所谓的"智能体框架"（agentic harness）——使其在编码任务中更加便捷、更加强大。

编码智能体是专为软件工程而设计的系统，其中值得关注的不仅是模型选择，还包括周围的支撑系统，包括代码仓库上下文（repo context）、工具设计（tool design）、提示缓存稳定性（prompt-cache stability）、记忆（memory）以及长会话连续性（long-session continuity）。

这一区分非常重要，因为当我们讨论 LLM 的编码能力时，人们常常将模型本身、推理行为和智能体产品混为一谈。但在深入编码智能体的具体细节之前，让我先简要梳理一下 LLM、推理模型（reasoning models）和智能体（agents）这三个更广泛概念之间的区别。

**LLM** 是核心的下一个 token 预测模型。**推理模型** 仍然是 LLM，但通常经过训练和/或提示（prompting），使其在推理阶段投入更多计算资源用于中间推理（intermediate reasoning）、验证（verification）或候选答案搜索（search over candidate answers）。

**智能体** 是构建在模型之上的一层，可以理解为一个围绕模型的控制循环（control loop）。通常，给定一个目标，智能体层（或框架）决定下一步检查什么、调用哪些工具、如何更新其状态以及何时停止等。

粗略地说，我们可以这样理解它们之间的关系：LLM 是引擎，推理模型是增强版引擎（更强大，但使用成本更高），而智能体框架帮助我们更好地使用模型。这个类比并不完美，因为我们也可以将传统 LLM 和推理 LLM 作为独立模型使用（在聊天 UI 或 Python 会话中），但我希望它能传达核心观点。

<img src="https://substack-post-media.s3.amazonaws.com/public/images/09a4d839-d572-4eab-a2ee-47f644a746e5_3501x885.png" alt="图 2" style="zoom: 25%;" />

<p align="center"><em>图 2：传统 LLM、推理 LLM（即推理模型）与封装在智能体框架中的 LLM 之间的关系。LLM 是引擎，推理模型是增强版引擎，智能体框架则帮助更好地使用模型。</em></p>

换言之，智能体是在环境中反复调用模型的系统。

简而言之，我们可以这样概括：

- **LLM（大语言模型）：** 原始模型
- **推理模型（Reasoning model）：** 经过优化的 LLM，能够输出中间推理轨迹（reasoning traces）并进行更多自验证
- **智能体（Agent）：** 一个循环，使用模型加上工具、记忆和环境反馈
- **智能体框架（Agent harness）：** 围绕智能体的软件脚手架，负责管理上下文、工具使用、提示、状态和控制流
- **编码框架（Coding harness）：** 智能体框架的一个特例；即面向软件工程的任务特定框架，负责管理代码上下文、工具、执行和迭代反馈

如上所列，在智能体和编码工具的语境中，我们还会遇到两个常用术语——**智能体框架**（agent harness）和（智能体式）**编码框架**（coding harness）。编码框架是围绕模型的软件脚手架，帮助模型高效地编写和编辑代码。智能体框架的范围更广，不局限于编码（例如 OpenClaw）。Codex 和 Claude Code 可以被视为编码框架。

无论如何，更优秀的 LLM 为推理模型提供了更好的基础（推理模型通常需要额外的训练），而框架则能从推理模型中挖掘出更多能力。

当然，LLM 和推理模型也能够独立完成编码任务（无需框架），但编码工作远不仅仅是生成下一个 token。大量工作涉及代码仓库导航、搜索、函数查找、差异应用（diff application）、测试执行、错误检查，以及将所有相关信息保持在上下文中。（程序员可能知道这是相当耗费脑力的工作，这也是我们在编码时不希望被打断的原因 :)

<img src="https://substack-post-media.s3.amazonaws.com/public/images/76f2c37e-1996-4f30-96cd-e2e555169873_2227x992.png" alt="图 3" style="zoom: 25%;" />

<p align="center"><em>图 3：编码框架包含三个层次——模型家族、智能体循环和运行时支撑。模型提供"引擎"，智能体循环驱动迭代式问题解决（观察→分析→选择→执行），运行时支撑提供基础设施。</em></p>

这里的要点是：一个优秀的编码框架可以让推理模型和非推理模型都比在简单聊天框中表现得强大得多，因为它在上下文管理等方面提供了关键支持。

## 为什么框架如此重要

如上一节所述，当我们提到**框架**（harness）时，通常指的是围绕模型的软件层，负责组装提示、暴露工具、跟踪文件状态、应用编辑、运行命令、管理权限、缓存稳定前缀、存储记忆等等。

如今，在使用 LLM 时，与直接提示模型或使用网页聊天 UI（更接近于"与上传文件聊天"）相比，这一层在很大程度上塑造了用户体验。

在我看来，当前各 LLM 的基础版本能力已经非常接近（例如 GPT-5.4、Opus 4.6 和 GLM-5 的基础版本），框架往往是决定某个 LLM 比另一个表现更好的区分因素。

这是一种推测，但我认为如果我们将最新、最强大的开放权重 LLM（如 GLM-5）放入类似的框架中，它很可能可以在 Codex 中与 GPT-5.4 表现相当，或在 Claude Code 中与 Claude Opus 4.6 表现相当。话虽如此，针对特定框架的后训练（post-training）通常是有益的。例如，OpenAI 历史上一直维护着独立的 GPT-5.3 和 GPT-5.3-Codex 变体。

在下一节中，我将结合我的 *Mini Coding Agent* 更具体地讨论编码框架的核心组件：https://github.com/rasbt/mini-coding-agent

<img src="https://substack-post-media.s3.amazonaws.com/public/images/82c0f343-afec-4a9f-b8fe-b60f7ad5db5f_3396x971.png" alt="图 4" style="zoom: 25%;" />

<p align="center"><em>图 4：编码智能体/编码框架的六大主要特性概览——实时仓库上下文、提示结构与缓存复用、结构化工具与权限、上下文缩减与输出管理、记录与记忆、委派与子智能体。</em></p>

顺便说明，在本文中，为简便起见，我将"编码智能体"（coding agent）和"编码框架"（coding harness）这两个术语交替使用。（严格来说，智能体是模型驱动的决策循环，而框架是围绕智能体提供上下文、工具和执行支持的软件脚手架。）

<img src="https://substack-post-media.s3.amazonaws.com/public/images/89ec8895-15ba-4f84-b600-190a40b58d62_2069x1285.png" alt="图 5" style="zoom: 25%;" />

<p align="center"><em>图 5：Mini Coding Agent 的终端界面截图。这是一个精简但功能完整的、从零构建的编码智能体，使用纯 Python 实现，无外部依赖。</em></p>

## 编码智能体的六大核心组件

以下是编码智能体的六个主要组件。你可以查看我的精简但功能完整的、从零构建的 Mini Coding Agent（纯 Python 实现）源代码，获取更具体的代码示例。代码通过注释标注了下面讨论的六个组件：

```
##############################
#### Six Agent Components ####
##############################
# 1) Live Repo Context -> WorkspaceContext
# 2) Prompt Shape And Cache Reuse -> build_prefix, memory_text, prompt
# 3) Structured Tools, Validation, And Permissions -> build_tools, run_tool, validate_tool, approve, parse, path, tool_*
# 4) Context Reduction And Output Management -> clip, history_text
# 5) Transcripts, Memory, And Resumption -> SessionStore, record, note_tool, ask, reset
# 6) Delegation And Bounded Subagents -> tool_delegate
```

### 1. 实时仓库上下文（Live Repo Context）

这可能是最显而易见的组件，但同时也是最重要的组件之一。

当用户说"修复测试"或"实现 xyz"时，模型应该知道它是否处于一个 Git 仓库中、位于哪个分支上、哪些项目文档可能包含说明等等。

这是因为这些细节往往会改变或影响正确的操作方向。例如，"修复测试"并不是一个自包含的指令。如果智能体能够看到 AGENTS.md 或项目的 README，它可能了解到应该运行哪个测试命令等。如果它知道仓库的根目录和布局，就可以在正确的位置查找，而不是盲目猜测。

此外，Git 分支、状态和提交记录也能提供更多关于当前正在进行哪些更改以及应该聚焦在哪里的上下文信息。

<img src="https://substack-post-media.s3.amazonaws.com/public/images/2e3a1e6a-4eb5-4b60-b52f-0a4ee880dbca_2085x1428.png" alt="图 6" style="zoom: 25%;" />

<p align="center"><em>图 6：智能体框架首先构建一个小型工作区摘要（包括 Git 状态、目录结构、项目文档等"稳定事实"），然后将其与用户请求组合，形成带有完整项目上下文的组合提示。</em></p>

这里的要点是：编码智能体在任何工作开始之前就预先收集信息（作为工作区摘要的"稳定事实"），这样它不会在每次提示时都从零开始、毫无上下文地工作。

### 2. 提示结构与缓存复用（Prompt Shape and Cache Reuse）

一旦智能体获取了仓库视图，下一个问题就是如何将这些信息提供给模型。前图展示了这方面的简化视图（"组合提示：前缀 + 请求"），但在实践中，如果每次用户查询都重新组合并重新处理工作区摘要，将相当浪费计算资源。

也就是说，编码会话具有重复性，智能体规则通常保持不变。工具描述通常也保持不变。甚至工作区摘要通常也（基本）保持不变。主要变化通常是最新的用户请求、最近的对话记录，可能还有短期记忆。

"智能"运行时不会在每一轮都将所有内容重建为一个巨大的无差别提示，如下图所示。

<img src="https://substack-post-media.s3.amazonaws.com/public/images/92d9467c-1333-40f3-8d5d-c8bc0ffebb11_2698x1001.png" alt="图 7" style="zoom: 25%;" />

<p align="center"><em>图 7：智能体框架将提示分为稳定的提示前缀（通用指令 + 工具描述 + 工作区摘要）和变化的会话状态（短期记忆 + 对话记录 + 用户请求）两部分，以实现高效缓存复用。</em></p>

与第 1 节的主要区别在于：第 1 节关注的是收集仓库事实，而这里我们关注的是如何高效地打包和缓存这些事实，以供重复的模型调用使用。

"稳定提示前缀"（Stable prompt prefix）意味着其中包含的信息不会频繁变化。它通常包含通用指令、工具描述和工作区摘要。如果没有重要变化，我们不希望在每次交互中都从头重新构建它。

其他组件的更新频率更高（通常每轮更新一次），包括短期记忆、最近的对话记录和最新的用户请求。

简而言之，"稳定提示前缀"的缓存机制就是智能运行时试图复用那一部分。

### 3. 结构化工具、验证与权限（Structured Tools, Validation, and Permissions）

工具的访问和使用是让系统从"聊天"向"智能体"转变的关键所在。

普通模型可以用自然语言建议命令，但编码框架中的 LLM 应该能够做更聚焦、更实用的事情——实际执行命令并获取结果（而不是我们手动执行命令后将结果粘贴回聊天中）。

但框架不会让模型随意发挥任意语法，而是通常提供一个预定义的允许工具列表，这些工具具有明确的名称、清晰的输入和清晰的边界。（当然，Python 的 `subprocess.call` 之类的工具也可以包含其中，这样智能体也能执行任意广泛的 shell 命令。）

工具使用的流程如下图所示。

<img src="https://substack-post-media.s3.amazonaws.com/public/images/7aff251f-0ce2-44f1-9792-5449c24d5600_2172x927.png" alt="图 8" style="zoom: 25%;" />

<p align="center"><em>图 8：工具使用的完整流程——模型发出结构化操作（①），框架进行验证（②），可选地请求用户批准（③），执行操作（④⑤），最后将截断后的有界结果反馈回循环（⑥）。</em></p>

为了说明这一点，以下是在我的 Mini Coding Agent 中用户通常看到的示例。（它不如 Claude Code 或 Codex 那样美观，因为它非常精简，使用纯 Python 实现，没有任何外部依赖。）

<img src="https://substack-post-media.s3.amazonaws.com/public/images/6ff4770e-c3a5-442f-a657-ef9bec6b9862_2493x2031.png" alt="图 9" style="zoom: 25%;" />

<p align="center"><em>图 9：Mini Coding Agent 中工具调用批准请求的实际终端截图。模型请求执行 shell 命令，框架暂停并请求用户确认（输入 y/n），通过后才实际执行。</em></p>

在这里，模型必须选择框架能够识别的操作，如列出文件、读取文件、搜索、运行 shell 命令、写入文件等。它还必须以框架可以检查的格式提供参数。

因此，当模型请求执行某个操作时，运行时会暂停并执行程序化检查：

- "这是一个已知的工具吗？"
- "参数是否有效？"
- "这需要用户批准吗？"
- "请求的路径是否在工作区内？"

只有当这些检查全部通过后，才会实际执行任何操作。

当然，运行编码智能体本身存在一定风险，但框架检查同时也提高了可靠性，因为模型不会执行完全任意的命令。

此外，除了拒绝格式错误的操作和批准门控之外，文件访问也可以通过检查文件路径来限制在仓库范围内。

从某种意义上说，框架给了模型更少的自由度，但同时也提高了可用性。

### 4. 上下文缩减与输出管理（Context Reduction and Output Management）

上下文膨胀（context bloat）不是编码智能体独有的问题，而是 LLM 普遍面临的挑战。当然，如今的 LLM 支持越来越长的上下文（我最近撰写了关于使这在计算上更可行的注意力变体的文章），但长上下文仍然代价高昂，并且可能引入额外的噪声（当存在大量不相关信息时）。

编码智能体在多轮对话中比普通 LLM 更容易受到上下文膨胀的影响，因为存在重复的文件读取、冗长的工具输出、日志等。

如果运行时以完整保真度保留所有这些内容，它将很快耗尽可用的上下文 token。因此，一个好的编码框架在处理上下文膨胀方面通常比普通聊天 UI 的简单截断或摘要要复杂得多。

从概念上讲，编码智能体中的上下文压缩可能如下图所示的工作方式。具体来说，我们正在进一步放大上一节图 8 中的截断（clip，即步骤 6）部分。

<img src="https://substack-post-media.s3.amazonaws.com/public/images/1d61d701-1f2b-4010-9a1f-2cefc7265bde_2495x1213.png" alt="图 10" style="zoom: 25%;" />

<p align="center"><em>图 10：上下文压缩策略示意——大型工具输出被截断（clipping），较早的重复文件读取被去重（dedup），完整的对话记录在重新进入提示之前被压缩为紧凑摘要（compact transcript）。</em></p>

一个最小框架至少使用两种压缩策略来管理这一问题。

第一种是**截断**（clipping），它缩短过长的文档片段、大型工具输出、记忆笔记和对话记录条目。换言之，它防止任何一段文本仅仅因为碰巧冗长就占据整个提示预算。

第二种策略是**对话记录缩减或摘要化**（transcript reduction or summarization），它将完整的会话历史（下一节将详细介绍）转化为更小的、可用于提示的摘要。

这里的一个关键技巧是：保持近期事件更丰富，因为它们对当前步骤更可能重要。而对较旧的事件则更积极地压缩，因为它们可能不太相关。

此外，我们还会对较早的文件读取进行去重，这样模型就不会仅仅因为某个文件在会话早期被多次读取就一直看到相同的文件内容。

总的来说，我认为这是优秀的编码智能体设计中被低估的、看似枯燥的部分之一。许多表面上的"模型质量"实际上是上下文质量。

### 5. 对话记录、记忆与会话恢复（Transcripts, Memory, and Resumption）

在实践中，本文涵盖的所有 6 个核心概念都是高度交织的，不同的小节和图从不同的焦点或缩放级别来讨论它们。在上一节中，我们讨论了历史的提示时使用以及如何构建紧凑的对话记录。那里的问题是：过去有多少内容应该在下一轮返回到模型中？因此重点是压缩、截断、去重和时效性。

现在，本节——结构化会话记忆——关注的是历史的存储时结构。这里的问题是：智能体随时间保持什么作为永久记录？因此重点是运行时将更完整的对话记录保持为持久状态，同时还有一个更轻量的记忆层，它更小，会被修改和压缩，而不是仅仅追加。

总结来说，编码智能体将状态分为（至少）两层：

- **工作记忆（Working memory）：** 智能体显式维护的小型、精炼状态
- **完整对话记录（Full transcript）：** 涵盖所有用户请求、工具输出和 LLM 响应

<img src="https://substack-post-media.s3.amazonaws.com/public/images/e58efdfb-9c19-42e8-a016-90b41b51ef15_2438x1346.png" alt="图 11" style="zoom: 25%;" />

<p align="center"><em>图 11：会话状态的双层存储结构——新事件同时被追加到完整对话记录（Full Transcript，全量持久化）和工作记忆（Working Memory，精炼摘要）中。磁盘上的会话文件通常以 JSON 格式存储。</em></p>

上图展示的两个主要会话文件——完整对话记录和工作记忆——通常以 JSON 文件的形式存储在磁盘上。如前所述，完整对话记录存储整个历史，如果我们关闭智能体，它是可以恢复的。工作记忆更像是一个精炼版本，包含当前最重要的信息，这与紧凑对话记录有一定关联。

但紧凑对话记录和工作记忆有着略微不同的职责。紧凑对话记录用于提示重建（prompt reconstruction），其任务是为模型提供近期历史的压缩视图，使其无需在每轮都查看完整对话记录即可继续对话。工作记忆更多用于任务连续性（task continuity），其任务是跨轮次维护一个小型的、显式管理的关于重要事项的摘要——比如当前任务、重要文件和最近的笔记。

按照上图中的步骤 4，最新的用户请求以及 LLM 响应和工具输出将作为"新事件"被记录到完整对话记录和工作记忆中，在下一轮中（为减少图中的混乱未在上图中显示）。

### 6. 委派与有界子智能体（Delegation and Bounded Subagents）

一旦智能体拥有了工具和状态，下一个有用的能力就是委派。

原因在于，它允许我们通过子智能体将某些工作并行化为子任务，从而加速主任务。例如，主智能体可能正在处理一个任务，但还需要一个辅助答案——例如哪个文件定义了某个符号、某个配置文件的内容是什么，或者某个测试为什么失败。将这些拆分为有界子任务，而不是强制一个循环同时承载所有工作线程，是非常有用的。

（在我的 mini coding agent 中，实现更为简单，子智能体仍然是同步运行的，但核心思想是相同的。）

子智能体只有在继承了足够上下文才能执行实际工作时才有用。但如果我们不加限制，就会有多个智能体重复工作、触碰相同的文件或生成更多子智能体等等。

因此，棘手的设计问题不仅仅是如何生成子智能体，还在于如何约束它 :)。

<img src="https://substack-post-media.s3.amazonaws.com/public/images/81b2ae42-ea42-40bf-b2ba-fdfcf9b87912_2438x990.png" alt="图 12" style="zoom: 25%;" />

<p align="center"><em>图 12：子智能体委派机制——主智能体将子任务委派给子智能体，后者继承足够的上下文来发挥作用（如只读的仓库视图和任务说明），但运行在更严格的边界内（受限的递归深度、受限的工具集）。</em></p>

这里的技巧是：子智能体继承了足够的上下文来发挥作用，但同时也受到约束（例如，只读模式和受限的递归深度）。

Claude Code 很早就支持子智能体了，Codex 最近也添加了这个功能。Codex 通常不会强制子智能体进入只读模式，而是让它们继承主智能体的大部分沙箱和批准设置。因此，边界更多是关于任务范围、上下文和深度的。

## 总结

以上各节试图涵盖编码智能体的主要组件。如前所述，它们在实现中或多或少地深度交织在一起。然而，我希望逐一介绍有助于建立关于编码框架如何运作的整体心智模型，以及为什么它们可以使 LLM 比简单的多轮聊天更有用。

<img src="https://substack-post-media.s3.amazonaws.com/public/images/4fe9e9f0-b04f-4c3e-be1f-fbd74b41c4aa_3396x971.png" alt="图 13" style="zoom: 25%;" />

<p align="center"><em>图 13：编码框架的六个主要特性总结——从左到右依次为：实时仓库上下文、提示结构与缓存复用、结构化工具与权限、上下文缩减与输出管理、记录与记忆、委派与子智能体。</em></p>

如果你有兴趣在干净、极简的 Python 代码中看到这些实现，你可能会喜欢我的 [Mini Coding Agent](https://github.com/rasbt/mini-coding-agent)。

## 关于 OpenClaw 的补充说明

OpenClaw 可能是一个有趣的比较对象，但它不完全是同一种类型的系统。

OpenClaw 更像是一个本地的通用智能体平台，它也能编码，而不是专门的（终端）编码助手。

它与编码框架仍有几个重叠之处：

- 它在工作区中使用提示和指令文件，如 AGENTS.md、SOUL.md 和 TOOLS.md
- 它维护 JSONL 会话文件，包括对话记录压缩和会话管理
- 它可以生成辅助会话和子智能体
- 等等

然而，如前所述，两者的侧重点是不同的。编码智能体针对在代码仓库中工作、请求编码助手检查文件、编辑代码和高效运行本地工具的用户进行了优化。OpenClaw 则更多针对跨聊天、频道和工作区运行许多长期存在的本地智能体进行了优化，编码只是其中几个重要工作负载之一。

---

> **译注：** 原文末尾包含作者关于其新书 *Build A Reasoning Model (From Scratch)* 的预售信息，主要涵盖推理模型评估、推理时扩展（inference-time scaling）、自精炼（self-refinement）、强化学习（reinforcement learning）和蒸馏（distillation）等主题。感兴趣者可访问 [Amazon](https://www.amazon.com) 或 [Manning](https://www.manning.com) 了解详情。

---

*本文翻译自 [Components of a Coding Agent](https://magazine.sebastianraschka.com/p/components-of-a-coding-agent)，作者 Sebastian Raschka。*
