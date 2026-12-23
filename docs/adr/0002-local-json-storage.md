# Local-first JSON storage in the Application Support directory

所有数据仅保存在本机，不上传。v1 只有「随手记」与各提醒项的完成事件两类很小的集合，因此决定存为 `~/Library/Application Support/HeiQiaoBa Desk/` 下的单个 JSON 文件：启动时读入内存，每次变更后以原子写入替换文件。不采用 SwiftData（为这点数据引入 Core Data 栈与迁移机制不划算，且容易滑向 iCloud 同步）或 SQLite（适合大数据量与查询，这里用不上）。代价是数据结构变化时需自行处理版本与迁移，但单文件格式便于检查、备份与迁移。

每日饮水累计与达标状态按本地时间 00:00 从喝水事件派生重置，事件本身按发生时间永久保留。
