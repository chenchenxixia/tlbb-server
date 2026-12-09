# 第三方组件与许可证

本仓库是个人整合的 Docker 封装，**不是**下列项目的官方发布，与各作者无隶属关系。
各组件的版权归原作者所有，使用时请遵守对应许可证。

## 1. TLBB-ShellTools（一键安装 / 环境脚本 / 资源包）

- 项目：https://github.com/anson338/TLBB-ShellTools
- 作者：anson338
- 用途：天龙服务端一键安装、删档、监听/自动备份脚本，以及 `Config.tar.gz`、`MySQL.tar.gz`、`ODBC.tar.gz`、`lib.tar.gz` 等资源包。
- **许可证状态：该仓库未提供 LICENSE 文件，GitHub API 也未识别到 SPDX 许可证。**
  按默认版权规则，代码版权归原作者所有，**不等于自动获得公开再分发授权**。
- 本仓库在其基础上做了容器化、菜单整合、路径调整和部分逻辑修正，仅用于个人单机/学习架设。
  如果原作者认为本仓库的分发方式不合适，请通过仓库 Issue 联系，我会立即删除相关文件或镜像。

## 2. billing_go（billing 登录计费程序）

- 项目：https://github.com/liuguangw/billing_go
- 作者：流光（liuguangw）
- 许可证：MIT
- 本仓库中的 `init/run/billing/billing` 为按原项目构建/打包的二进制；`config.yaml` 为运行配置模板。

### MIT License

```
MIT License

Copyright (c) 2018 流光

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## 3. 其他运行环境组件

| 组件 | 来源 / 许可证 |
|---|---|
| CentOS 7 base image | CentOS Project，GPLv2 |
| MySQL 5.1.73 RPM | MySQL AB / Oracle，GPLv2 |
| MyODBC 3.51 | MySQL AB，GPL / 商业双许可（按上游声明） |
| unixODBC | unixODBC Project，LGPL |
| 32 位兼容库 | 各自发行版许可证 |

## 4. 不包含的内容

本仓库和镜像**不包含**《天龙八部》游戏客户端、`tlbb.tar.gz` 游戏服务端数据、商业授权文件或账号数据。
请确保你对使用的服务端数据、客户端和商业组件拥有合法使用权。
