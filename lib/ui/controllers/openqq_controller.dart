import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:get/get.dart';
import 'package:global_repository/global_repository.dart';
import 'package:settings/settings.dart';

import '../../core/config/environment_config.dart';
import '../../core/config/service_ports.dart';
import '../../core/constants/scripts.dart' as scripts;
import '../../core/utils/file_utils.dart';
import 'neronet_controller.dart';
import 'terminal_controller.dart';

class OpenQQDefaults {
  static const String storageKey = 'openqq_instance';
  static const String autoStopVncKey = 'openqq_auto_stop_vnc';

  static const String version = 'v0.4.0';
  static const String installRoot = '/root/OpenQQ';
  static const String installMarker = '/root/.openqq-android/installed.json';

  static const int display = 1;
  static const int webPort = 17860;
  static const int vncPort = 5900;
  static const int novncPort = 6080;
  static const int oneBotPort = ServicePorts.defaultOneBotWsPort;
  static const String whitelistSentinel =
      'default:FriendMessage:9999999999';

  static const List<String> assets = [
    'openqq-install.sh',
    'openqq-start.sh',
    'openqq-stop.sh',
    'openqq-vnc-start.sh',
    'openqq-vnc-stop.sh',
    'openqq-display-start.sh',
    'openqq-node-start.sh',
  ];
}

class OpenQQInstance {
  String version = '';
  String qq = '';
  String selfId = '';
  String accessToken = '';
  String webUiUrl = '';
  String webUiToken = '';
  String lastError = '';

  bool installed = false;
  bool running = false;
  bool starting = false;
  bool stopping = false;
  bool installing = false;
  bool loggedIn = false;
  bool vncRunning = false;
  bool astrBotConnected = false;

  int webPort = OpenQQDefaults.webPort;
  int vncPort = OpenQQDefaults.vncPort;
  int novncPort = OpenQQDefaults.novncPort;
  int oneBotPort = OpenQQDefaults.oneBotPort;
  int display = OpenQQDefaults.display;

  Map<String, dynamic> toStorage() => {
        'version': version,
        'qq': qq,
        'selfId': selfId,
        'accessToken': accessToken,
        'loggedIn': loggedIn,
        'webPort': webPort,
        'vncPort': vncPort,
        'novncPort': novncPort,
        'oneBotPort': oneBotPort,
        'display': display,
      };

  void applyStorage(Map<String, dynamic> data) {
    version = data['version']?.toString() ?? version;
    qq = data['qq']?.toString() ?? qq;
    selfId = data['selfId']?.toString() ?? selfId;
    accessToken = data['accessToken']?.toString() ?? accessToken;
    loggedIn = data['loggedIn'] == true;
    webPort = _int(data['webPort'], webPort);
    vncPort = _int(data['vncPort'], vncPort);
    novncPort = _int(data['novncPort'], novncPort);
    oneBotPort = _int(data['oneBotPort'], oneBotPort);
    display = _int(data['display'], display);
  }

  static int _int(dynamic value, int fallback) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }
}

class OpenQQController extends GetxController {
  final OpenQQInstance instance = OpenQQInstance();
  final RxBool autoStopVnc = true.obs;
  final RxBool busy = false.obs;

  HomeController get _home => Get.find<HomeController>();

  File get _installMarkerFile =>
      File('${scripts.ubuntuPath}${OpenQQDefaults.installMarker}');
  File get _astrBotConfigFile =>
      File('${scripts.ubuntuPath}/root/AstrBot/data/cmd_config.json');
  File get _astrBotSeedConfigFile =>
      File('${scripts.ubuntuPath}/root/cmd_config.json');
  File get _openQQConfigFile =>
      File('${scripts.ubuntuPath}${OpenQQDefaults.installRoot}/config/openqq.json');
  File get _statusFile => File(
      '${scripts.ubuntuPath}${OpenQQDefaults.installRoot}/.runtime/status.json');

  String _runtimeBuffer = '';
  Timer? _logPollTimer;
  Timer? _statusPollTimer;
  int _watchedLogOffset = 0;
  bool _autoStopVncScheduled = false;
  int _astrBotLogOffset = 0;

  @override
  void onClose() {
    _logPollTimer?.cancel();
    _logPollTimer = null;
    _statusPollTimer?.cancel();
    _statusPollTimer = null;
    super.onClose();
  }

  @override
  void onInit() {
    super.onInit();
    _load();
    unawaited(refreshInstalled());
  }

  void _load() {
    final stored = box?.get(OpenQQDefaults.storageKey);
    if (stored is Map) {
      instance.applyStorage(Map<String, dynamic>.from(stored));
    }
    final stop = box?.get(OpenQQDefaults.autoStopVncKey);
    if (stop is bool) autoStopVnc.value = stop;
  }

  void _save() {
    box?.put(OpenQQDefaults.storageKey, instance.toStorage());
  }

  void setAutoStopVnc(bool value) {
    autoStopVnc.value = value;
    box?.put(OpenQQDefaults.autoStopVncKey, value);
    update();
  }

  /// Called before AstrBot starts so the aiocqhttp token in AstrBot and
  /// OpenQQ stay identical without requiring a second restart.
  Future<void> syncAstrBotConfig() async {
    if (!await _installMarkerFile.exists()) return;
    if (_home.isAstrBotRunning.value || _home.isAstrBotStarting.value) return;
    try {
      final config = await _readJsonMap(_astrBotConfigFile) ??
          await _readJsonMap(_astrBotSeedConfigFile);
      if (config == null) return;
      final platforms = config['platform'];
      if (platforms is! List) return;
      Map<String, dynamic>? platform;
      for (final item in platforms) {
        if (item is Map && item['type']?.toString() == 'aiocqhttp') {
          platform = Map<String, dynamic>.from(item);
          break;
        }
      }
      if (platform == null) {
        await _syncOpenQQConfig(updateAstrBot: true);
        return;
      }
      var token = platform['ws_reverse_token']?.toString().trim() ?? '';
      if (token.isEmpty) {
        final openQQ = await _readJsonMap(_openQQConfigFile);
        final reverseWs = openQQ?['reverseWs'];
        if (reverseWs is List && reverseWs.isNotEmpty) {
          final first = reverseWs.first;
          if (first is Map) {
            token = first['token']?.toString().trim() ?? '';
          }
        }
        if (token.isEmpty) token = _newToken();
      }
      platform['ws_reverse_host'] = '0.0.0.0';
      platform['ws_reverse_port'] = OpenQQDefaults.oneBotPort;
      platform['ws_reverse_token'] = token;
      for (var i = 0; i < platforms.length; i++) {
        final item = platforms[i];
        if (item is Map && item['type']?.toString() == 'aiocqhttp') {
          platforms[i] = platform;
          break;
        }
      }
      _ensureWhitelistSentinel(config);
      await _writeJsonMap(_astrBotConfigFile, config);
      await _writeJsonMap(_astrBotSeedConfigFile, config);
      await _syncOpenQQConfig(updateAstrBot: false);
    } catch (e) {
      Log.w('同步 AstrBot OpenQQ 配置失败: $e', tag: 'OpenQQ');
    }
  }

  Future<void> refreshInstalled() async {
    try {
      if (!await _installMarkerFile.exists()) {
        instance.installed = false;
        return;
      }
      final data = await _readJsonMap(_installMarkerFile);
      final version = data?['openqq']?.toString() ?? '';
      instance.version = version;
      instance.installed = version == OpenQQDefaults.version;
      if (instance.installed) {
        final config = await _readJsonMap(_openQQConfigFile);
        instance.accessToken =
            config?['accessToken']?.toString() ?? instance.accessToken;
      }
    } catch (e) {
      Log.e('读取 OpenQQ 安装状态失败: $e', tag: 'OpenQQ');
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
        'export ASTRBOT_GITHUB_PROXY=$proxy; bash /root/openqq-install.sh',
      );
      await _home.terminalTabManager.addCommandTerminalTab(
        title: '安装 OpenQQ',
        command: command,
        showInTerminal: true,
        onDoneMarker: '__OPENQQ_INSTALL_DONE__',
        onOutput: (output) {
          if (output.contains('__OPENQQ_ALREADY_INSTALLED__')) {
            instance.lastError = '';
          }
        },
        onCommandDone: () {
          instance.installing = false;
          busy.value = false;
          unawaited(refreshInstalled());
        },
        onCommandExit: (code) {
          if (code != 0) {
            instance.lastError = 'OpenQQ 安装失败，退出码 $code';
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
      throw StateError('OpenQQ 尚未安装');
    }
    await _copyAssetsToUbuntu();
    if (await _home.isPortAvailable(ServicePorts.dashboardPort)) {
      throw StateError('请先启动 AstrBot');
    }
    // 切换框架：NeroNet 在跑时先停掉它，避免 QQ 带着 neronet_live_binding.so 的注入
    if (Get.isRegistered<NeroNetController>()) {
      final other = Get.find<NeroNetController>();
      if (other.instance.running || other.instance.starting) {
        Log.w('检测到 NeroNet 在运行，先停止它再启动 OpenQQ', tag: 'OpenQQ');
        try {
          await other.stop();
          for (var i = 0;
              i < 60 && (other.instance.running || other.instance.stopping);
              i++) {
            await Future<void>.delayed(const Duration(milliseconds: 500));
          }
          await Future<void>.delayed(const Duration(seconds: 1));
        } catch (e) {
          Log.w('停止 NeroNet 失败: $e', tag: 'OpenQQ');
        }
      }
    }
    instance.starting = true;
    instance.running = false;
    instance.loggedIn = instance.selfId.isNotEmpty || instance.loggedIn;
    instance.lastError = '';
    _runtimeBuffer = '';
    busy.value = true;
    update();
    try {
      await _syncOpenQQConfig(updateAstrBot: false);
      // Run inside the existing proot shell instead of starting another
      // login_ubuntu proot session. Nested proot sessions on Android can
      // receive SIGTERM when the OpenQQ display starts.
      instance.webUiUrl = 'http://127.0.0.1:${OpenQQDefaults.webPort}';
      _save();
      await _home.terminalTabManager.addSystemTerminalTab();
      final tab = _home.terminalTabManager.tabs.last;
      tab.pty?.writeString('bash /root/openqq-display-start.sh\n');
      _watchOpenQQTerminal(tab.id);
      _watchOpenQQStatus();
      var listening = false;
      for (var attempt = 0; attempt < 40; attempt++) {
        if (!await _home.isPortAvailable(OpenQQDefaults.webPort)) {
          listening = true;
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      if (!listening) {
        instance.starting = false;
        instance.running = false;
        instance.lastError = 'OpenQQ 未监听 WebUI 端口，请查看终端日志';
        busy.value = false;
        update();
        return;
      }
      instance.starting = false;
      instance.running = true;
      instance.vncRunning = true;
      busy.value = false;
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
    _logPollTimer?.cancel();
    _logPollTimer = null;
    _statusPollTimer?.cancel();
    _statusPollTimer = null;
    _autoStopVncScheduled = false;
    instance.stopping = true;
    busy.value = true;
    update();
    try {
      await _home.prepareTerminalEnvironment();
      final command = _ubuntuCommand('bash /root/openqq-stop.sh');
      await _home.terminalTabManager.addCommandTerminalTab(
        title: '停止 OpenQQ',
        command: command,
        showInTerminal: false,
        onCommandExit: (_) {
          instance.running = false;
          instance.starting = false;
          instance.loggedIn = false;
          instance.vncRunning = false;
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

  Future<void> startVnc() async {
    await _home.prepareTerminalEnvironment();
    await _home.terminalTabManager.addCommandTerminalTab(
      title: '启动 OpenQQ 登录画面',
      command: _ubuntuCommand('bash /root/openqq-vnc-start.sh'),
      showInTerminal: true,
      onOutput: (output) {
        if (output.contains('noVNC:')) {
          instance.vncRunning = true;
          update();
        }
      },
      onCommandExit: (code) {
        if (code == 0) {
          instance.vncRunning = true;
        }
        update();
      },
    );
  }

  Future<void> stopVnc() async {
    await _home.prepareTerminalEnvironment();
    await _home.terminalTabManager.addCommandTerminalTab(
      title: '停止 OpenQQ 登录画面',
      command: _ubuntuCommand('bash /root/openqq-vnc-stop.sh'),
      showInTerminal: false,
      onCommandExit: (_) {
        instance.vncRunning = false;
        update();
      },
    );
  }

  void _watchOpenQQTerminal(String tabId) {
    _logPollTimer?.cancel();
    _watchedLogOffset = 0;
    _logPollTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final tabs = _home.terminalTabManager.tabs;
      final index = tabs.indexWhere((tab) => tab.id == tabId);
      if (index < 0) {
        _logPollTimer?.cancel();
        _logPollTimer = null;
        return;
      }
      final log = tabs[index].logText;
      if (log.length < _watchedLogOffset) {
        _watchedLogOffset = 0;
      }
      if (log.length <= _watchedLogOffset) return;
      final chunk = log.substring(_watchedLogOffset);
      _watchedLogOffset = log.length;
      _parseRuntimeOutput(chunk);
    });
  }

  void _markLoggedIn(String selfId) {
    instance.loggedIn = true;
    instance.running = true;
    instance.starting = false;
    if (selfId.isNotEmpty && selfId != '0') {
      instance.selfId = selfId;
      instance.qq = selfId;
    }
    _save();
    update();
    if (autoStopVnc.value && !_autoStopVncScheduled) {
      _autoStopVncScheduled = true;
      Future<void>.delayed(const Duration(seconds: 3), () {
        if (autoStopVnc.value && instance.running) {
          unawaited(stopVnc());
        }
      });
    }
  }

  void _watchOpenQQStatus() {
    _statusPollTimer?.cancel();
    _autoStopVncScheduled = false;
    final mainTabs = _home.terminalTabManager.tabs;
    final mainTab = mainTabs.where((tab) => tab.id == 'fixed_astrbot');
    _astrBotLogOffset = mainTab.isEmpty ? 0 : mainTab.first.logText.length;
    _statusPollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      Map<String, dynamic>? data;
      try {
        data = await _readJsonMap(_statusFile);
      } catch (_) {
        return;
      }
      if (data == null) return;
      final phase = data['phase']?.toString() ?? '';
      final selfId = data['self_id']?.toString() ?? '';
      if (phase == 'session_ready' &&
          selfId.isNotEmpty &&
          selfId != '0' &&
          !instance.loggedIn) {
        _markLoggedIn(selfId);
      } else if (phase == 'offline' || phase == 'hook_error') {
        if (instance.loggedIn || instance.lastError.isEmpty) {
          instance.loggedIn = false;
          instance.selfId = '';
          instance.qq = '';
          _save();
          if (phase == 'hook_error') {
            instance.lastError = 'OpenQQ 会话异常，请查看终端日志';
          }
          update();
        }
      }

      // Fallback: AstrBot only logs 适配器已连接 after OpenQQ's reverse WS
      // is actually up, which is the definitive login-ready signal.
      if (!instance.loggedIn) {
        final tabs = _home.terminalTabManager.tabs;
        final fixed = tabs.where((tab) => tab.id == 'fixed_astrbot');
        if (fixed.isNotEmpty) {
          final log = fixed.first.logText;
          if (log.length < _astrBotLogOffset) _astrBotLogOffset = 0;
          if (log.length > _astrBotLogOffset) {
            final chunk = log.substring(_astrBotLogOffset);
            _astrBotLogOffset = log.length;
            if (chunk.contains('适配器已连接')) {
              _markLoggedIn(instance.selfId);
            }
          }
        }
      }
    });
  }

  Future<void> _copyAssetsToUbuntu() async {
    final root = Directory('${scripts.ubuntuPath}/root');
    await root.create(recursive: true);
    for (final name in OpenQQDefaults.assets) {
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

  void _parseRuntimeOutput(String output) {
    instance.starting = false;
    instance.running = true;
    _runtimeBuffer += output;
    if (_runtimeBuffer.length > 16384) {
      _runtimeBuffer =
          _runtimeBuffer.substring(_runtimeBuffer.length - 16384);
    }
    final text = _runtimeBuffer;

    final version = RegExp(r'OpenQQ\s+([0-9.]+)\s+QQ 版本=(\S+)')
        .firstMatch(text);
    if (version != null) {
      instance.version = 'v${version.group(1)}';
      instance.qq = version.group(2) ?? instance.qq;
    }

    final webUi = RegExp(
      r'WebUI=http://127\.0\.0\.1:(\d+)/#token=([0-9a-fA-F]+)',
    ).firstMatch(text);
    if (webUi != null) {
      instance.webPort = int.tryParse(webUi.group(1)!) ?? instance.webPort;
      instance.webUiToken = webUi.group(2)!;
      instance.webUiUrl = 'http://127.0.0.1:${instance.webPort}';
    }

    if (text.contains('hook_error') ||
        text.contains('"type":"offline"') ||
        text.contains('进程输出异常')) {
      instance.loggedIn = false;
      instance.lastError = 'OpenQQ 会话异常，请查看终端日志';
    }
    if (text.contains('noVNC:')) {
      instance.vncRunning = true;
    }
    _save();
    update();
  }

  bool _ensureWhitelistSentinel(Map<String, dynamic> config) {
    final settings = config['platform_settings'];
    if (settings is! Map) return false;
    if (settings['enable_id_white_list'] != true) return false;
    final whitelist = settings['id_whitelist'];
    if (whitelist is! List || whitelist.isNotEmpty) return false;
    whitelist.add(OpenQQDefaults.whitelistSentinel);
    return true;
  }

  Future<void> _syncOpenQQConfig({required bool updateAstrBot}) async {
    final astrBot = await _readJsonMap(_astrBotConfigFile);
    if (astrBot == null) {
      throw StateError('AstrBot 配置不存在，请先启动一次 AstrBot');
    }
    _ensureWhitelistSentinel(astrBot);
    final platforms = astrBot['platform'];
    final list = platforms is List ? platforms : <dynamic>[];
    if (platforms is! List) astrBot['platform'] = list;
    Map<String, dynamic>? platform;
    for (final item in list) {
      if (item is Map && item['type']?.toString() == 'aiocqhttp') {
        platform = Map<String, dynamic>.from(item);
        break;
      }
    }
    if (platform == null) {
      if (!updateAstrBot) {
        throw StateError('AstrBot 尚未配置 aiocqhttp，请重启 AstrBot 后再试');
      }
      platform = {
        'id': 'openqq',
        'type': 'aiocqhttp',
        'enable': true,
        'ws_reverse_host': '0.0.0.0',
        'ws_reverse_port': OpenQQDefaults.oneBotPort,
        'ws_reverse_token': _newToken(),
      };
      list.add(platform);
    }
    final existingToken =
        platform['ws_reverse_token']?.toString().trim() ?? '';
    final openQQBefore = await _readJsonMap(_openQQConfigFile);
    var openQQToken = '';
    final reverseWs = openQQBefore?['reverseWs'];
    if (reverseWs is List && reverseWs.isNotEmpty) {
      final first = reverseWs.first;
      if (first is Map) {
        openQQToken = first['token']?.toString().trim() ?? '';
      }
    }
    // An empty token is valid for aiocqhttp. Preserve it while AstrBot is
    // already running; generating a new one would require an AstrBot restart.
    final token = existingToken.isNotEmpty
        ? existingToken
        : (updateAstrBot
            ? (openQQToken.isNotEmpty ? openQQToken : _newToken())
            : '');
    platform['ws_reverse_host'] = '0.0.0.0';
    platform['ws_reverse_port'] = OpenQQDefaults.oneBotPort;
    platform['ws_reverse_token'] = token;
    if (updateAstrBot) {
      await _writeJsonMap(_astrBotConfigFile, astrBot);
      await _writeJsonMap(_astrBotSeedConfigFile, astrBot);
    }

    final openQQ = await _readJsonMap(_openQQConfigFile) ?? <String, dynamic>{};
    openQQ['version'] = 1;
    openQQ['qqRoot'] = '/opt/QQ';
    openQQ['webPort'] = OpenQQDefaults.webPort;
    openQQ['accessToken'] =
        openQQ['accessToken']?.toString().trim().isNotEmpty == true
            ? openQQ['accessToken'].toString()
            : _newToken();
    openQQ['ws'] = {
      'enabled': false,
      'host': '127.0.0.1',
      'port': 3001,
    };
    openQQ['reverseWs'] = [
      {
        'enabled': true,
        'url': 'ws://127.0.0.1:${OpenQQDefaults.oneBotPort}/ws',
        'token': token,
      }
    ];
    await _writeJsonMap(_openQQConfigFile, openQQ);
    instance.accessToken = openQQ['accessToken'].toString();
    _save();
  }

  String _newToken() {
    final random = Random.secure();
    return List.generate(32, (_) => random.nextInt(256))
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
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
