import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class OpenSourceLicensesPage extends StatelessWidget {
  const OpenSourceLicensesPage({super.key});

  Future<List<String>> _loadLicenses() async {
    final results = await Future.wait([
      rootBundle.loadString('LICENSES/BSD-3-Clause.txt'),
      rootBundle.loadString('LICENSES/AGPL-3.0.txt'),
      rootBundle.loadString('LICENSES/NeroNet-LICENSE.zh-CN.md'),
      rootBundle.loadString('LICENSES/NeroNet-LICENSE.txt'),
    ]);
    return results;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('开源许可')),
      body: FutureBuilder<List<String>>(
        future: _loadLicenses(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('读取许可证失败：${snapshot.error}'));
          }
          final bsd = snapshot.data![0];
          final agpl = snapshot.data![1];
          final neronetZh = snapshot.data![2];
          final neronetEn = snapshot.data![3];
          final textStyle = Theme.of(context).textTheme.bodySmall;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('本 App', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                const Text(
                  '许可证：BSD-3-Clause\n'
                  '根目录 LICENSE 与 LICENSES/BSD-3-Clause.txt 为完整文本。',
                ),
                const SizedBox(height: 16),
                Text(
                  'OpenQQ（独立组件）',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                const Text(
                  '许可证：GNU Affero General Public License v3.0\n'
                  '上游：https://github.com/feijx3/OpenQQ\n'
                  '版本：v0.4.0（commit 1f86aa3）\n\n'
                  'App 不把 OpenQQ 源码或二进制打包进 APK；安装时由脚本从上游获取。'
                  'App 会修改 package.json 的 allowScripts，并生成运行配置。'
                  '对应源码可从上述上游版本与本仓库 assets/openqq-install.sh 获取。\n\n'
                  '如果用户通过网络与修改后的 OpenQQ 交互，'
                  '可按上游地址获取对应源码；本仓库安装脚本也公开可用。',
                ),
                const SizedBox(height: 16),
                Text(
                  'NeroNet（独立组件，非开源）',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                const Text(
                  '许可证：NeroNet License（版本 2.2.2，适用于 2.2.2 及以后版本）\n'
                  '上游：https://github.com/RinkaSK/NeroNet\n'
                  '版本：2.3.3（linux-arm64-with-node）\n\n'
                  '该许可不是开源许可证：公开源码与发行包仅用于透明、学习和非商业自行部署。'
                  'App 不把 NeroNet 打包进 APK，安装时由脚本从上游 release 获取。'
                  'App 会生成运行配置 data/config/onebot_<uin>.json 的 wsClients（对接 AstrBot），'
                  '并提供启动/停止/登录画面(noVNC)/临时密码入口，不修改 NeroNet 程序文件。\n\n'
                  '许可证有中英两个版本、内容一致；如有差异以中文版为准。\n\n'
                  '本 App 是 NeroNet 的非官方二次发行：与 NeroNet 项目组（GitHub：RinkaSK）无关，'
                  '未获其认可，也不由其提供安全保证。NeroNet 官方仓库：https://github.com/RinkaSK/NeroNet\n'
                  '本发行版仅限非商业用途、不收取任何费用、不捆绑 QQ 安装包。',
                ),
                const SizedBox(height: 16),
                const Text(
                  '其他组件：AstrBot、NapCatQQ（旧版兼容，入口已隐藏）、'
                  'Code LFA 等，许可证以各上游仓库为准；'
                  '完整说明见仓库根目录 THIRD_PARTY_NOTICES.md。',
                ),
                const SizedBox(height: 16),
                Text(
                  'BSD-3-Clause 全文',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Divider(),
                SelectableText(bsd, style: textStyle),
                const SizedBox(height: 24),
                Text(
                  'AGPL-3.0 全文',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Divider(),
                SelectableText(agpl, style: textStyle),
                const SizedBox(height: 24),
                Text(
                  'NeroNet License 全文（中文，以中文版为准）',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Divider(),
                SelectableText(neronetZh, style: textStyle),
                const SizedBox(height: 24),
                Text(
                  'NeroNet License 全文（English）',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Divider(),
                SelectableText(neronetEn, style: textStyle),
              ],
            ),
          );
        },
      ),
    );
  }
}
