import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/analysis/analysis_preferences.dart';
import 'package:lichess_mobile/src/model/auth/auth_controller.dart';

import 'package:lichess_mobile/src/model/game/player.dart';
import 'package:lichess_mobile/src/model/user/user.dart';

import 'package:lichess_mobile/src/service/server_analysis_service.dart';
import 'package:lichess_mobile/src/utils/l10n_context.dart';
import 'package:lichess_mobile/src/widgets/acpl_chart.dart';
import 'package:lichess_mobile/src/widgets/feedback.dart';
import 'package:lichess_mobile/src/widgets/game_summary_table.dart';
import 'package:material_ui/material_ui.dart';

class const ServerAnalysisSummary({
  required final ServerAnalysisSource? serverAnalysisSource,
  required final PlayersAnalysis? playersAnalysis,
  required final IMap<String, String> pgnHeaders,
  required final AcplChartParams? acplChartParams,
  final Future<void> Function()? onRequestStudyAnalysis,

  /// Opens this game in the official Lichess app, where server computer
  /// analysis can be requested. Lichess Plus cannot request it itself.
  final Future<void> Function()? onOpenInOfficialApp,
  final LightUser? whiteUser,
  final LightUser? blackUser,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final analysisPrefs = ref.watch(analysisPreferencesProvider);

    final currentServerAnalysis = ref.watch(currentAnalysisProvider);

    if (analysisPrefs.enableServerAnalysis == false && serverAnalysisSource != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Column(
            mainAxisSize: MainAxisSize.max,
            children: [
              const Spacer(),
              Text(context.l10n.computerAnalysisDisabled),
              FilledButton.tonal(
                onPressed: () {
                  ref.read(analysisPreferencesProvider.notifier).toggleServerAnalysis();
                },
                child: Text(context.l10n.enable),
              ),
              const Spacer(),
            ],
          ),
        ),
      );
    }

    return playersAnalysis != null
        ? ListView(
            children: [
              if (serverAnalysisSource != null && serverAnalysisSource == currentServerAnalysis)
                const Padding(
                  padding: EdgeInsets.only(top: 16.0),
                  child: WaitingForServerAnalysis(),
                ),

              if (acplChartParams != null) AcplChart(params: acplChartParams!),
              GameSummaryTable(
                pgnHeaders: pgnHeaders,
                playersAnalysis: playersAnalysis!,
                whiteUser: whiteUser,
                blackUser: blackUser,
              ),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              if (serverAnalysisSource != null && currentServerAnalysis == serverAnalysisSource)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 16.0),
                    child: WaitingForServerAnalysis(),
                  ),
                ),
              if (serverAnalysisSource != null && onRequestStudyAnalysis != null)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16.0),
                    child: FilledButton.tonal(
                      onPressed: ref.watch(authControllerProvider) == null
                          ? () => showSnackBar(context, context.l10n.youNeedAnAccountToDoThat)
                          : () async {
                              try {
                                await onRequestStudyAnalysis!();
                              } catch (error) {
                                if (context.mounted) {
                                  showSnackBar(context, error.toString(), type: SnackBarType.error);
                                }
                              }
                            },
                      child: Text(context.l10n.requestAComputerAnalysis),
                    ),
                  ),
                )
              else ...[
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 16.0, horizontal: 24.0),
                    child: Text(
                      'No server analysis is available for this game.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                if (onOpenInOfficialApp != null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16.0),
                      child: FilledButton.tonalIcon(
                        onPressed: () async {
                          try {
                            await onOpenInOfficialApp!();
                          } catch (error) {
                            if (context.mounted) {
                              showSnackBar(context, error.toString(), type: SnackBarType.error);
                            }
                          }
                        },
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Open in official Lichess app'),
                      ),
                    ),
                  ),
              ],
              const Spacer(),
            ],
          );
  }
}

class const WaitingForServerAnalysis({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.max,
      children: [
        Image.asset('assets/images/stockfish/icon.webp', width: 30, height: 30),
        const SizedBox(width: 8.0),
        Text(context.l10n.waitingForAnalysis),
        const SizedBox(width: 8.0),
        const CircularProgressIndicator.adaptive(),
      ],
    );
  }
}
