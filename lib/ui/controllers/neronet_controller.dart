import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:get/get.dart';
import 'package:global_repository/global_repository.dart';
import 'package:settings/settings.dart';

import '../../core/config/environment_config.dart';
import '../../core/constants/scripts.dart' as scripts;
import '../../core/utils/file_utils.dart';
import 'openqq_controller.dart';
import 'terminal_controller.dart';

/// NeroNet (PRoot experimental support, 2.3.3+) defaults.
class NeroNetDefaults {
  static const String storageKey = 'neronet_instance';
  static const String version = '2.3.3';
  static const String installDir =
      '/root/NeroNet-2.3.3-linux-arm64-with-node';
  static const String installMarker = '/root/.neronet-android/installed.json';

  static const int webPort = 5099;
  static const int oneBotHttpPort = 3000;
  static const int oneBotWsPort = 3001;
  static const int vncPort = 5901;
  static const int novncPort = 6081;

  /// NeroNet 首次登录的 WebUI 临时管理密码（修改密码后该文件会被删除）。
  static const String initialPasswordFile =
      '/root/NeroNet-2.3.3-linux-arm64-with-node/data/webui-initial-password.txt';

  static const List<String> assets = [
    'neronet-install.sh',
    'neronet-start.sh',
    'neronet-stop.sh',
    'neronet-vnc-start.sh',
    'neronet-vnc-stop.sh',
  ];
}

class NeroNetInstance {
  String version = '';
  String selfId = '';
  String lastError = '';

  bool installed = false;
  bool running = false;
  bool starting = false;
  bool stopping = false;
  bool installing = false;
  bool loggedIn = false;
  bool vncRunning = false;

  Map<String, dynamic> toStorage() => {
        'version': version,
        'selfId': selfId,
        'loggedIn': loggedIn,
      };

  void applyStorage(Map<String, dynamic> data) {
    version = data['version']?.toString() ?? version;
    selfId = data['selfId']?.toString() ?? selfId;
    loggedIn = data['loggedIn'] == true;
  }
}

class NeroNetController extends GetxController {
  final NeroNetInstance instance = NeroNetInstance();
  final RxBool busy = false.obs;

  HomeController get _home => Get.find<HomeController>();

  File get _installMarkerFile =>
      File('${scripts.ubuntuPath}${NeroNetDefaults.installMarker}');
  File get _astrBotConfigFile =>
      File('${scripts.ubuntuPath}/root/AstrBot/data/cmd_config.json');
  File get _astrBotSeedConfigFile =>
      File('${scripts.ubuntuPath}/root/cmd_config.json');
  Directory get _oneBotConfigDir => Directory(
      '${scripts.ubuntuPath}${NeroNetDefaults.installDir}/data/config');

  String get webUiUrl => 'http://127.0.0.1:${NeroNetDefaults.webPort}';

  @override
  void onInit() {
    super.onInit();
    _load();
    unawaited(refreshInstalled());
  }

  void _load() {
    final stored = box?.get(NeroNetDefaults.storageKey);
    if (stored is Map) {
      instance.applyStorage(Map<String, dynamic>.from(stored));
    }
  }

  void _save() {
    box?.put(NeroNetDefaults.storageKey, instance.toStorage());
  }

  Future<void> refreshInstalled() async {
    try {
      if (!await _installMarkerFile.exists()) {
        instance.installed = false;
        instance.running = false;
        update();
        return;
      }
      final data = await _readJsonMap(_installMarkerFile);
      final version = data?['neronet']?.toString() ?? '';
      instance.version = version;
      instance.installed = version == NeroNetDefaults.version;
      if (instance.installed) {
        final running = !await _home.isPortAvailable(NeroNetDefaults.webPort);
        instance.running = running;
        if (running) await _refreshLoginState();
      } else {
        instance.running = false;
      }
    } catch (e) {
      Log.e('读取 NeroNet 安装状态失败: $e', tag: 'NeroNet');
      instance.installed = false;
    }
    update();
  }

  Future<void> install() async {
    if (instance.installing) return;
    instance.installing = true;
    instance.lastError = '';
    busy.value = true;
    update();
    try {
      await _home.prepareInitialUbuntuEnvironment();
      await _copyAssetsToUbuntu();
      final proxy = _shellQuote(EnvironmentConfig.githubProxy);
      final command = _ubuntuCommand(
        'export ASTRBOT_GITHUB_PROXY=$proxy; '
        'export NERONET_VERSION=${NeroNetDefaults.version}; '
        'bash /root/neronet-install.sh',
      );
      await _home.terminalTabManager.addCommandTerminalTab(
        title: '安装 NeroNet',
        command: command,
        showInTerminal: true,
        onDoneMarker: '__NERONET_INSTALL_DONE__',
        onCommandDone: () {
          instance.installing = false;
          busy.value = false;
          unawaited(refreshInstalled());
        },
        onCommandExit: (code) {
          if (code != 0) {
            instance.lastError = 'NeroNet 安装失败，退出码 $code';
          }
          instance.installing = false;
          busy.value = false;
          update();
        },
      );
    } catch (e) {
      instance.installing = false;
      busy.value = false;
      instance.lastError = e.toString();
      update();
      rethrow;
    }
  }

  Future<void> start() async {
    if (instance.running || instance.starting) return;
    await refreshInstalled();
    if (!instance.installed) {
      throw StateError('NeroNet 尚未安装');
    }
    await _copyAssetsToUbuntu();
    await _stopOtherFramework();
    instance.starting = true;
    instance.lastError = '';
    busy.value = true;
    update();
    try {
      // Same approach as OpenQQ: run inside the app's in-container shell so the
      // background supervisor survives the command's proot session.
      await _home.terminalTabManager.addSystemTerminalTab();
      final tab = _home.terminalTabManager.tabs.last;
      tab.pty?.writeString('bash /root/neronet-start.sh\n');
      var listening = false;
      for (var attempt = 0; attempt < 60; attempt++) {
        if (!await _home.isPortAvailable(NeroNetDefaults.webPort)) {
          listening = true;
          break;
        }
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      if (!listening) {
        instance.starting = false;
        instance.running = false;
        instance.lastError = 'NeroNet 未监听 WebUI 端口，请查看终端日志';
        busy.value = false;
        update();
        return;
      }
      instance.starting = false;
      instance.running = true;
      busy.value = false;
      await _refreshLoginState();
      update();
    } catch (e) {
      instance.starting = false;
      busy.value = false;
      instance.lastError = e.toString();
      update();
      rethrow;
    }
  }

  Future<void> stop() async {
    if (instance.stopping) return;
    instance.stopping = true;
    busy.value = true;
    update();
    try {
      await _home.prepareTerminalEnvironment();
      await _copyAssetsToUbuntu();
      final command = _ubuntuCommand('bash /root/neronet-stop.sh');
      await _home.terminalTabManager.addCommandTerminalTab(
        title: '停止 NeroNet',
        command: command,
        showInTerminal: false,
        onCommandExit: (_) {
          instance.running = false;
          instance.starting = false;
          instance.stopping = false;
          busy.value = false;
          update();
        },
      );
    } catch (e) {
      instance.stopping = false;
      busy.value = false;
      instance.lastError = e.toString();
      update();
      rethrow;
    }
  }

  /// 把 AstrBot 的 aiocqhttp 反向 WS（ws://127.0.0.1:6199/ws + token）
  /// 写进 NeroNet 的 OneBot 配置（onebot_<uin>.json 的 wsClients）。
  /// 返回是否有改动；有改动时调用方应重启 NeroNet 让配置生效。
  Future<bool> syncAstrBot() async {
    final astrBot = await _readJsonMap(_astrBotConfigFile) ??
        await _readJsonMap(_astrBotSeedConfigFile);
    if (astrBot == null) {
      throw StateError('未找到 AstrBot 配置，请先安装并启动一次 AstrBot');
    }
    var token = '';
    var port = 0;
    final platforms = astrBot['platform'];
    if (platforms is List) {
      for (final item in platforms) {
        if (item is Map && item['type']?.toString() == 'aiocqhttp') {
          token = item['ws_reverse_token']?.toString().trim() ?? '';
          port = int.tryParse(item['ws_reverse_port']?.toString() ?? '') ?? 0;
          break;
        }
      }
    }
    if (token.isEmpty || port == 0) {
      throw StateError('AstrBot 尚未配置 aiocqhttp（请先启动一次 AstrBot）');
    }
    if (!await _oneBotConfigDir.exists()) {
      throw StateError('NeroNet 尚未登录 QQ（没有 OneBot 配置）');
    }
    final files = (await _oneBotConfigDir.list().toList())
        .whereType<File>()
        .where((f) {
          final name = f.uri.pathSegments.last;
          return name.startsWith('onebot_') && name.endsWith('.json');
        })
        .toList();
    if (files.isEmpty) {
      throw StateError('NeroNet 尚未登录 QQ（没有 OneBot 配置）');
    }
    var changed = false;
    final entry = {
      'name': 'astrbot',
      'url': 'ws://127.0.0.1:$port/ws',
      'role': 'Universal',
      'enabled': true,
      'accessToken': token,
      'messageFormat': 'array',
      'reportSelfMessage': false,
      'reconnectIntervalMs': 5000,
    };
    for (final f in files) {
      final cfg = await _readJsonMap(f);
      if (cfg == null) continue;
      final networks = cfg['networks'] is Map
          ? Map<String, dynamic>.from(cfg['networks'] as Map)
          : <String, dynamic>{};
      cfg['networks'] = networks;
      final clients = networks['wsClients'] is List
          ? List<dynamic>.from(networks['wsClients'] as List)
          : <dynamic>[];
      networks['wsClients'] = clients;
      final idx = clients
          .indexWhere((c) => c is Map && c['name']?.toString() == 'astrbot');
      var fileChanged = false;
      if (idx < 0) {
        clients.add(entry);
        fileChanged = true;
      } else {
        final merged =
            Map<String, dynamic>.from(clients[idx] as Map)..addAll(entry);
        if (jsonEncode(merged) != jsonEncode(clients[idx])) {
          clients[idx] = merged;
          fileChanged = true;
        }
      }
      if (fileChanged) {
        await _writeJsonMap(f, cfg);
        changed = true;
      }
    }
    return changed;
  }

  /// 切换框架：如果 OpenQQ 正在运行，先把它停掉，避免旧 QQ 带着
  /// openqq-bootstrap.so 的注入被 NeroNet 复用。
  Future<void> _stopOtherFramework() async {
    try {
      if (!Get.isRegistered<OpenQQController>()) return;
      final other = Get.find<OpenQQController>();
      if (!other.instance.running && !other.instance.starting) return;
      Log.w('检测到 OpenQQ 在运行，先停止它再启动 NeroNet', tag: 'NeroNet');
      await other.stop();
      for (var i = 0;
          i < 60 && (other.instance.running || other.instance.stopping);
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    } catch (e) {
      Log.w('停止 OpenQQ 失败: $e', tag: 'NeroNet');
    }
  }

  /// 读取 NeroNet WebUI 首次登录的临时管理密码（不存在时返回 null）。
  Future<String?> readInitialPassword() async {
    try {
      final file = File(
          '${scripts.ubuntuPath}${NeroNetDefaults.initialPasswordFile}');
      if (!await file.exists()) return null;
      final text = (await file.readAsString()).trim();
      return text.isEmpty ? null : text;
    } catch (_) {
      return null;
    }
  }

  /// 启动 noVNC（x11vnc 5901 → websockify 6081），显示 NeroNet 的 QQ 登录画面。
  Future<void> startVnc() async {
    await _copyAssetsToUbuntu();
    await _home.prepareTerminalEnvironment();
    await _home.terminalTabManager.addCommandTerminalTab(
      title: '启动 NeroNet 登录画面',
      command: _ubuntuCommand('bash /root/neronet-vnc-start.sh'),
      showInTerminal: true,
      onOutput: (output) {
        if (output.contains('noVNC:')) {
          instance.vncRunning = true;
          update();
        }
      },
      onCommandExit: (code) {
        if (code == 0) instance.vncRunning = true;
        update();
      },
    );
  }

  Future<void> stopVnc() async {
    await _home.prepareTerminalEnvironment();
    await _home.terminalTabManager.addCommandTerminalTab(
      title: '停止 NeroNet 登录画面',
      command: _ubuntuCommand('bash /root/neronet-vnc-stop.sh'),
      showInTerminal: false,
      onCommandExit: (_) {
        instance.vncRunning = false;
        update();
      },
    );
  }

  Future<void> _refreshLoginState() async {
    try {
      if (!await _oneBotConfigDir.exists()) return;
      final files = await _oneBotConfigDir.list().toList();
      for (final f in files) {
        final name = f.uri.pathSegments.isEmpty ? '' : f.uri.pathSegments.last;
        final m = RegExp(r'^onebot_(\d+)\.json$').firstMatch(name);
        if (m != null) {
          instance.selfId = m.group(1)!;
          instance.loggedIn = true;
          _save();
          update();
          return;
        }
      }
    } catch (_) {
      // ignore
    }
  }

  Future<void> _copyAssetsToUbuntu() async {
    final root = Directory('${scripts.ubuntuPath}/root');
    await root.create(recursive: true);
    for (final name in NeroNetDefaults.assets) {
      final target = File('${root.path}/$name');
      await AssetsUtils.copyAssetToPath(
        'assets/$name',
        target.path,
        forceCopy: true,
      );
    }
  }

  String _ubuntuCommand(String body) {
    final common = '${RuntimeEnvir.homePath}/common.sh';
    return 'source ${_shellQuote(common)}\n'
        'login_ubuntu ${_shellQuote(body)}\n';
  }

  String _shellQuote(String value) {
    return "'${value.replaceAll("'", "'\"'\"'")}'";
  }

  Future<Map<String, dynamic>?> _readJsonMap(File file) async {
    if (!await file.exists()) return null;
    var text = await file.readAsString();
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    final decoded = jsonDecode(text);
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  Future<void> _writeJsonMap(File file, Map<String, dynamic> data) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(data),
      flush: true,
    );
  }
}
