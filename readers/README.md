# 校园数据读取模块

[首页](../README.md) · [接口与响应字段](../docs/接口说明.md) · [同步与缓存](../docs/架构.md)

Flutter 客户端常规同步使用本科教务和畅课。本学期课程同步复用章节与活动查询，读取可见的课程资料目录和作业附件信息。校园服务按需查询，门户卡片解析与快照导出供独立开发工具使用。读取范围以当前用户在学校页面上的权限为准。所有示例只读，不涉及选课、申请、评教、作业提交、答题或下载附件。

## 可接入的数据

| 功能 | 读到的数据 | 调用入口 |
|---|---|---|
| 学业完成查询 | 方案名称、要求学分、已获学分、本学期已选学分、当前缺口 | `progress` |
| 按本人培养方案展示学业完成树 | 年级、专业代码、修读类型、分层课程组、学分及门数、子组要求、限选原文 | `auditPlans`、`audit`，可加 `includeRules: true` |
| 分模块完成度 | 课程组层级、学分要求、完成学分、达标标记 | `groups` |
| 组内课程 | 课程号、课程名、学分、修读学期、已选、通过、未修读等状态 | `group` |
| 个人培养方案 | 适用年级、专业、修读要求、课程组树、课程目录 | `plans`、`curriculum` |
| 教务课表 | 日期依据、周次、节次、教师、地点、调课与未排课数量 | `timetable` |
| 考试安排 | 已排考试、考场、座位号，可选查“安排中”课程与批次统计 | `exams`，可加 `includePending: true` |
| 课程任务 | 作业和测验、所属课程、标题、截止时间 | 门户 `courseTasks` 或畅课 `tasks` |
| 畅课任务详情 | 作业说明、计分占比、分组和提交次数、附件信息、线上测验起止时间 | 畅课 `detail` |
| 畅课课程目录 | 本人课程、学期、教师、院系、学分 | `courses` |
| 资料和历史作业 | 按章节索引资料，保留移出待办的作业、截止时间、提交要求和附件信息 | `resources`、`homeworks` |
| 本人考勤和计分组成 | 点名时间、本人状态、计分组名称与占比 | `attendance`、`grading` |
| 畅课公告 | 当前学期课程公告和平台公告的标题、时间、正文与附件名 | `bulletins`，指定 `scope` 和 `page` |
| 畅课学习进度 | 本人的完成百分比及活动计数 | `learning`，指定当前课程的 `courseId` |
| 可约教室 | 查询日期、教室、座位数与可约时段 | `rooms`，指定 `date` |
| 实验室 | 名称、位置和当天可约标记 | `labs`，可传 `keyword`、`previous` |
| 校园卡 | 余额与状态、近期流水 | `balance`、`transactions` |
| 门户日程 | 按日期分组的标题、起止时间、地点、节次配置 | `calendarEvents`、`lessonEvents` |
| 待办与通知 | 门户待办角标、当前通知列表条数 | `taskBadge`、`notificationCount` |
| 门户服务 | 常用应用、全部服务的分组与入口标识 | `myApps`、`serviceSections` |
| 登录状态 | 当前会话是否能返回本人资料 | `signedIn` |

本科成绩和公共实践场馆预约使用学校入口。没有接入完整成绩、GPA 和独立选课系统。课程组通过情况、计分组成和作业关闭状态都不能用来推断个人得分或提交结果。

## 模块与运行环境

- [session.mjs](session.mjs) 分站检查业务状态。[academic.mjs](academic.mjs) 和 [lms.mjs](lms.mjs) 只在各自的学校页面执行。
- [portal.mjs](portal.mjs) 按门户卡片解析选定响应。[snapshots.mjs](snapshots.mjs) 生成[测试快照](../docs/接口说明.md#44-导出测试快照)，仅显式调用保存函数时写入文件。
- [services.mjs](services.mjs) 在对应的学校业务页面读取预约状态和校园卡信息。[学校入口清单](../cuc_app/tool/campus_sites.mjs)决定服务能否在客户端查询。校园卡数据不进入快照，测试只用合成记录。
- 以下示例以仓库根目录中的 ES 模块为起点。需要宿主先提供本人已登录的专用页面对象，支持 `page.evaluate`。登录和验证码由本人在学校页面完成。普通 Node 进程不会自动获得学校的登录状态。
- `jwPage`、`lmsPage` 和 `portalPage` 分别对应当前操作的教务功能页、畅课页和门户页。请勿记录密码、Cookie、统一认证票据、完整响应或网络日志。

### 分站检查

在新开的本人教务页和畅课页上执行。两个站点独立返回状态，仅检查实际业务请求，不自动登录或修改浏览器状态。

```js
const { checkCampusAccess } = await import('./readers/session.mjs')
const { academic, lms } = await checkCampusAccess({ jwPage, lmsPage })
```

状态含义见[接口说明](../docs/接口说明.md#11-检查业务会话)。

### 先读学分

```js
const root = './readers/'
const { readAcademic } = await import(root + 'academic.mjs')
const progress = await jwPage.evaluate(readAcademic, { part: 'progress' })
// progress.needed / earned / enrolled / remaining
// progress.planValueDiffers 提示个人方案中的已修值是否和学业完成结果不同
```

`remaining` 从要求学分减去已获学分，未把在修课程提前算作已获。校方的模块、必修和选修规则仍需分别核对。

### 展开一个课程组

```js
const tree = await jwPage.evaluate(readAcademic, { part: 'groups' })
const target = tree.groups.find(g => g.KZM === '专业核心课程组')
if (target) {
  const page1 = await jwPage.evaluate(readAcademic, {
    part: 'group', groupId: target.KZH, pageNumber: 1
  })
  // page1.courses 是本页记录，page1.total 是总记录数，page1.enrolled 是本组已选学分
}
```

每页 10 条。按需翻页，读到最后一页即停止。若 `total` 为 `null`，先检查响应，不要无限翻页。给多个方案的账号选择主修时，先用 `plans` 看方案名，再在使用的模块里核对方案顺序。

### 换到对应的教务功能页

| 目标 | 传给 `jwPage.evaluate(readAcademic, options)` 的 `options` | 主要返回值 |
|---|---|---|
| 方案列表 | `{ part: 'plans' }` | 方案名称、类别、专业、要求学分 |
| 方案详情 | `{ part: 'curriculum' }` | `plan`、`groups`、`courses` |
| 本学期课表 | `{ part: 'timetable' }` | `calendar`、`periods`、`classes`、`changes`、`unscheduledCount` |
| 学期和本周课表 | `{ part: 'timetable', week: 'current', includeTerm: true }` | 额外返回 `termClasses` 和 `termChanges`，学期查询失败时保留本周结果并标记 `TERM_PARTIAL` |
| 本周课表 | `{ part: 'timetable', week: 'current' }` | 根据北京时间和教务周次查询 |
| 指定教学周 | `{ part: 'timetable', week: 5 }` | 同一学期内按周读取 |
| 本学期考试 | `{ part: 'exams' }` | `term`、`exams` |
| 同时查待排与统计 | `{ part: 'exams', includePending: true }` | 另有 `pendingExams`、`examSummary`、`warnings` |

教务页「安排中」对应 `pendingExams`。正常空列表为 `[]`，读取失败或与汇总数不符时为 `null`，请检查 `warnings`。登录失效时停止读取。原有 `exams` 调用保持不变。

### 读取门户卡片

```js
const { collectPortal } = await import('./readers/portal.mjs')
const result = await collectPortal(portalPage)
if (result.warnings.length) console.warn(result.warnings)
if (result.view === 'home') {
  // result.courseTasks、result.calendarEvents、result.myApps、result.taskBadge
} else {
  // result.serviceSections，每组含 name 和 services
}
```

`collectPortal` 会刷新传入的页面并读取该页的网络事件。只传入集成程序专门打开的标签页，避免干扰自己正在用的页面或另一套监听器。已有其他浏览器连接方式时，可将已解析的响应交给 `parsePortalResponse(cardId, method, json)`，无需依赖 EgoLite 的事件接口。

### 从待办打开畅课任务详情

```js
const { readLms } = await import('./readers/lms.mjs')
const { courseTasks } = await lmsPage.evaluate(readLms, { part: 'tasks' })
const item = courseTasks.find(t => t.type === 'homework' && t.is_locked === false)
if (item) {
  const { task, detail } = await lmsPage.evaluate(readLms, { part: 'detail', task: item })
  // task.title、detail.deadline、detail.description、detail.uploads
}
```

也可传入门户 `result.courseTasks` 中的一项。读取详情时会先向畅课重新核对待办，`exam` 自动走课程测验列表。任务已移出列表或锁定时停止，刷新列表后再选择。详见[接口说明](../docs/接口说明.md)第 4 节。

### 按需查询

课程公告用 `{ part: 'bulletins', scope: 'term', page: 1 }`，平台公告将 `scope` 改为 `platform`。学习进度用 `{ part: 'learning', courseId }`。由登录页面提供当前身份，调用方无需传入学号。

校园服务使用 `readService`，在学校门户完成登录跳转后调用。教室的 `date` 格式为 `YYYY-MM-DD`。实验室翻页需要维持同一搜索列表，`previous` 传已显示的实验室数量，下一次返回扩展后的完整列表。校园卡流水的 `days` 可传 1、7、30，`complete` 默认关闭。具体校验见[校园服务接口](../docs/接口说明.md#5-校园服务)。

## 离线验证

在项目根目录执行。测试仅使用 Node 内置模块和构造响应。

```powershell
$tests = Get-ChildItem readers/test,cuc_app/tool -File -Filter '*.test.mjs' | ForEach-Object FullName
node --test $tests
node cuc_app/tool/bundle_readers.mjs --check
```

修改读取器、[学期选择](../cuc_app/tool/read_semester.mjs)、[身份确认](../cuc_app/tool/confirm_student.mjs)或[站点清单](../cuc_app/tool/campus_sites.mjs)后，执行 `node cuc_app/tool/bundle_readers.mjs`，再运行检查。

[并发测试](test/throughput.test.mjs)把同时发出的请求放在一轮并反向返回，核对最终结果、请求集合和顺序不变。在六门模拟课程下，畅课的 25 个请求由 25 轮降至 13 轮，教务课表的 9 个请求由 9 轮降至 6 轮。轮次只衡量相互等待的次数，实际耗时受网页和网络影响。
