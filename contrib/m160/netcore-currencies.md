# Forever 角色货币同步

适用于 vmangos 1.12.1（build 5875）和支持 NCX1 v2 的 NetCoreClient。
借鉴 TrinityCore forever 的角色货币快照和荣誉奖励流程，沿用 vmangos 自己的物品、荣誉和存档逻辑。

| CurrencyTypes ID | 余额来源 | 存档方式 |
| --- | --- | --- |
| 515 暗月马戏团奖券 | 随身物品 19182 的数量，不含银行及邮件 | 直接读取物品，不重复记账 |
| 1792 荣誉点数 | 每笔新获得的正数荣誉取整数部分，排除非荣誉击杀，上限 25,000 | 角色库 `character_netcore_currency` |

## 部署

在仓库根目录执行以下命令。若角色库使用其他名称，请替换 `characters`。

```sh
mysql characters < sql/custom/netcore_currency.sql
```

使用与世界库版本匹配的源码编译并重启 `mangosd`。启动日志中的
`NetCore currencies: Darkmoon tickets from bags, honor ledger enabled` 表示已启用荣誉。
建表脚本可以重复执行。未安装此表时，服务端仅同步奖券，也不会补记期间获得的荣誉。

荣誉按角色记录。登录时与其他角色数据一起读取，有变动时随角色保存事务写入。
永久删除角色时清理对应记录。旧版军衔、周贡献和历史击杀保持原有计算方式，登录和每周结算均不补发。
当前没有荣誉消费、跨角色转移或周上限逻辑。

## 线协议

1. 客户端进世界后使用 `CMSG_LUA_USAGE` 发送小端 `uint32` 魔数 `0x3158434E`（NCX1）和 `uint32` 版本。
2. 服务端用 `SMSG_NETCORE_HELLO` 回复双方支持的较低版本。未协商或只支持 v1 的会话不会收到货币包。
3. 每次成功协商 v2 后，服务端发送 `SMSG_NETCORE_CURRENCIES`（833，`0x341`）。包体是 `uint8 count` 和重复 count 次的 `uint32 currencyID, uint32 quantity`。零余额也包含在内。
4. 之后每 500 毫秒检查一次，有变化才重发完整快照。客户端整体替换余额，再发出 `CURRENCY_DISPLAY_UPDATE`。首次同步的增量为零。
5. 退出角色后清除协商状态。下一角色需要重新协商。客户端没有设置余额的请求。

## 联调检查

在配套 NetCoreClient 仓库根目录，使用 .NET 10 和本地专用测试账号运行下列命令。
通过环境变量 `NC_TEST` 和 `NC_TEST_PW` 提供账号和密码。脚本只连接本机 3724 和 8085 端口。
示例角色名为 Ncwar，预期随身奖券、荣誉均为零。按实际余额替换参数，未安装荣誉表时将最后一个参数改为 `off`。

```sh
dotnet run --file tools/CheckNetCoreCurrencies.cs -- Ncwar 0 0
```

- 用未协商、v1、v2 三种方式进入世界。前两种不应收到 833。v2 重发握手应重新获得完整快照，余额未变时不应周期性重复发包。
- 将荣誉点数设为在背包显示，核对货币列表、详情和背包的数字。新增荣誉后检查重登余额，确认周贡献未重复计入。
- 将奖券在背包与银行间移动，检查随身数同步变化。未安装荣誉表时，快照应只含 515。
