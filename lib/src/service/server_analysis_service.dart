import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lichess_mobile/src/model/auth/auth_controller.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/common/eval.dart';
import 'package:lichess_mobile/src/model/common/id.dart';
import 'package:lichess_mobile/src/model/common/node.dart';
import 'package:lichess_mobile/src/model/common/preloaded_data.dart';
import 'package:lichess_mobile/src/model/common/socket.dart';
import 'package:lichess_mobile/src/model/common/uci.dart';
import 'package:lichess_mobile/src/model/game/game_socket_events.dart';
import 'package:lichess_mobile/src/model/settings/general_preferences.dart';
import 'package:lichess_mobile/src/network/socket.dart';
import 'package:lichess_mobile/src/network/socket_host.dart';
import 'package:logging/logging.dart';

part 'server_analysis_service.freezed.dart';

final _logger = Logger('ServerAnalysisService');

@Freezed(copyWith: false)
sealed class const ServerAnalysisSource._() with _$ServerAnalysisSource {
  const factory studyChapter({required StudyId studyId, required StudyChapterId chapterId}) =
      _StudyChapterServerAnalysisSource;
}

const Duration kMaxWaitForServerAnalysis = Duration(minutes: 10);

/// A provider for [ServerAnalysisService].
final serverAnalysisServiceProvider = Provider<ServerAnalysisService>((Ref ref) {
  final service = ServerAnalysisService(ref);
  ref.listen(
    generalPreferencesProvider.select((prefs) => prefs.socketRouting),
    (_, _) => service._onRoutingChanged(),
  );
  return service;
}, name: 'ServerAnalysisServiceProvider');

class ServerAnalysisService(final Ref ref) {
  StreamSubscription<SocketEvent>? _socketSubscription;

  final _currentAnalysis = ValueNotifier<ServerAnalysisSource?>(null);

  Completer<void>? _analysisCompleter;

  final _analysisProgress = ValueNotifier<(ServerAnalysisSource, ServerEvalEvent)?>(null);

  /// The current study chapter being analyzed.
  ValueListenable<ServerAnalysisSource?> get currentAnalysis => _currentAnalysis;

  /// The last analysis progress event received from the server.
  ValueListenable<(ServerAnalysisSource, ServerEvalEvent)?> get lastAnalysisEvent =>
      _analysisProgress;

  SocketClient? _socketClient;

  /// Reopens the analysis socket on a host of the new route.
  void _onRoutingChanged() {
    final client = _socketClient;
    if (client != null && !client.isDisposed && client.isActive) client.connect();
  }

  /// Request server analysis for a study chapter.
  ///
  /// This will return a future that completes when the server analysis is launched (but not when
  /// it is finished).
  Future<void> requestStudyAnalysis(ServerAnalysisSource source) async {
    // If we are already listening for analysis updates of this study chapter,
    // don't tear everything down and reconnect.
    if (_currentAnalysis.value == source &&
        _socketSubscription != null &&
        _analysisCompleter != null) {
      return;
    }

    _cancelAnalysis();

    final uri = Uri(
      path: switch (source) {
        _StudyChapterServerAnalysisSource(:final studyId) => '/study/$studyId/socket/v6',
      },
    );

    _socketClient = SocketClient(
      uri,
      channelFactory: ref.read(webSocketChannelFactoryProvider),
      getSession: () => ref.read(authControllerProvider),
      packageInfo: ref.read(preloadedDataProvider).requireValue.packageInfo,
      deviceInfo: ref.read(preloadedDataProvider).requireValue.deviceInfo,
      sri: ref.read(preloadedDataProvider).requireValue.sri,
      resolveHost: ref.read(socketHostResolverProvider).resolve,
      onHostFailure: ref.read(socketHostResolverProvider).reportFailure,
    );
    _socketClient!.connect();
    _analysisCompleter = Completer<void>();
    _socketSubscription = _socketClient!.stream.listen(
      (event) {
        if (event.topic == 'analysisProgress') {
          final data = ServerEvalEvent.fromJson(event.data as Map<String, dynamic>);

          _analysisProgress.value = (source, data);

          if (data.isAnalysisComplete) {
            if (_analysisCompleter != null && !_analysisCompleter!.isCompleted) {
              _analysisCompleter?.complete();
            }
          }
        }
      },
      onDone: () {
        _cancelAnalysis();
      },
      cancelOnError: true,
    );

    final chapterId = switch (source) {
      _StudyChapterServerAnalysisSource(:final chapterId) => chapterId,
    };
    _currentAnalysis.value = source;
    _socketClient!.firstConnection
        .timeout(const Duration(seconds: 3))
        .onError((e, st) {
          _logger.severe('Error connecting to analysis socket', e, st);
          _cancelAnalysis();
        })
        .whenComplete(() {
          _socketClient!.send('requestAnalysis', chapterId);
        });

    _analysisCompleter?.future.timeout(kMaxWaitForServerAnalysis).whenComplete(() {
      _cancelAnalysis();
    });
  }

  /// Cancel the ongoing server analysis, if any.
  void _cancelAnalysis() {
    _socketSubscription?.cancel();
    _socketSubscription = null;
    _currentAnalysis.value = null;
    _analysisCompleter = null;
    if (_socketClient?.isDisposed != true) {
      _socketClient?.dispose();
      _socketClient = null;
    }
  }

  /// Merge the ongoing analysis from the server into the given node tree.
  static void mergeOngoingAnalysis(Node n1, Map<String, dynamic> n2) {
    final eval = n2['eval'] as Map<String, dynamic>?;
    final cp = eval?['cp'] as int?;
    final mate = eval?['mate'] as int?;
    final pgnEval = cp != null
        ? PgnEvaluation.pawns(pawns: cpToPawns(cp))
        : mate != null
        ? PgnEvaluation.mate(mate: mate)
        : null;
    final glyphs = n2['glyphs'] as List<dynamic>?;
    final glyph = glyphs?.first as Map<String, dynamic>?;
    final comments = n2['comments'] as List<dynamic>?;
    final comment = (comments?.first as Map<String, dynamic>?)?['text'] as String?;
    final children = n2['children'] as List<dynamic>? ?? [];
    final pgnComment = pgnEval != null ? PgnComment(eval: pgnEval, text: comment) : null;
    if (n1 is Branch) {
      if (pgnComment != null) {
        if (n1.lichessAnalysisComments == null) {
          n1.lichessAnalysisComments = [pgnComment];
        } else {
          n1.lichessAnalysisComments!.removeWhere((c) => c.eval != null);
          n1.lichessAnalysisComments!.add(pgnComment);
        }
      }
      if (glyph != null) {
        n1.nags ??= [glyph['id'] as int];
      }
    }
    for (final c in children) {
      final n2child = c as Map<String, dynamic>;
      final uci = n2child['uci'] as String;
      final n1child = n1.childById(UciCharPair.fromUci(uci));
      if (n1child != null) {
        mergeOngoingAnalysis(n1child, n2child);
      } else {
        final san = n2child['san'] as String;
        final move = Move.parse(uci)!;
        n1.addChild(
          Branch(
            position: n1.position.playUnchecked(move),
            sanMove: SanMove(san, move),
            isCollapsed: children.length > 1,
          ),
        );
      }
    }
  }
}

/// A provider that exposes the study chapter currently being analyzed by the server.
final currentAnalysisProvider =
    NotifierProvider.autoDispose<CurrentAnalysis, ServerAnalysisSource?>(
      CurrentAnalysis.new,
      name: 'CurrentAnalysisProvider',
    );

class CurrentAnalysis() extends Notifier<ServerAnalysisSource?> {
  @override
  ServerAnalysisSource? build() {
    final listenable = ref.watch(serverAnalysisServiceProvider).currentAnalysis;

    listenable.addListener(_listener);

    ref.onDispose(() {
      listenable.removeListener(_listener);
    });

    return listenable.value;
  }

  void _listener() {
    final source = ref.read(serverAnalysisServiceProvider).currentAnalysis.value;
    if (state != source) {
      state = source;
    }
  }
}
