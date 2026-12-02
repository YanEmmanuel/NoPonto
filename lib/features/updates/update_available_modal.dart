import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/platform/native_android_bridge.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import 'app_update_service.dart';

Future<void> showUpdateAvailableModal({
  required BuildContext context,
  required ReleaseInfo release,
  required String currentVersion,
  required VoidCallback onSkipVersion,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => _UpdateAvailableDialog(
      release: release,
      currentVersion: currentVersion,
      onSkipVersion: onSkipVersion,
    ),
  );
}

class _UpdateAvailableDialog extends StatefulWidget {
  const _UpdateAvailableDialog({
    required this.release,
    required this.currentVersion,
    required this.onSkipVersion,
  });

  final ReleaseInfo release;
  final String currentVersion;
  final VoidCallback onSkipVersion;

  @override
  State<_UpdateAvailableDialog> createState() => _UpdateAvailableDialogState();
}

class _UpdateAvailableDialogState extends State<_UpdateAvailableDialog> {
  bool _downloading = false;
  double? _progress;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _downloadedFilePath;
  String? _statusMessage;
  CancelToken? _cancelToken;

  bool get _supportsInAppInstall =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      widget.release.downloadUrl.toLowerCase().endsWith('.apk');

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  List<String> _parseReleaseHighlights(String rawBody) {
    final lines = rawBody
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .where((line) => !line.startsWith('###'))
        .where((line) => !line.toLowerCase().contains('full changelog'))
        .map((line) {
          var clean = line.replaceFirst(RegExp(r'^[-*•]\s*'), '');
          clean = clean.replaceAll('`', '');
          clean = clean.replaceAll('**', '');
          return clean.trim();
        })
        .where((line) => line.isNotEmpty)
        .toList();
    return lines.take(8).toList();
  }

  String _formatMb(int bytes) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';
  }

  Future<void> _startUpdateFlow() async {
    if (_downloading) return;

    if (_downloadedFilePath != null && File(_downloadedFilePath!).existsSync()) {
      await _triggerInstall(_downloadedFilePath!);
      return;
    }

    if (!_supportsInAppInstall) {
      await _openExternalFallback();
      return;
    }

    setState(() {
      _downloading = true;
      _progress = 0.0;
      _receivedBytes = 0;
      _totalBytes = widget.release.assetSizeBytes ?? 0;
      _statusMessage = 'Baixando atualização...';
    });

    final cancelToken = CancelToken();
    _cancelToken = cancelToken;

    try {
      final tempDir = await getTemporaryDirectory();
      final updatesDir = Directory(p.join(tempDir.path, 'updates'));
      if (!updatesDir.existsSync()) {
        await updatesDir.create(recursive: true);
      }

      final fileName =
          widget.release.assetName ?? 'NoPonto-${widget.release.tagName}.apk';
      final targetPath = p.join(updatesDir.path, fileName);
      final targetFile = File(targetPath);
      if (targetFile.existsSync()) {
        await targetFile.delete();
      }

      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(minutes: 5),
          followRedirects: true,
        ),
      );

      await dio.download(
        widget.release.downloadUrl,
        targetPath,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          if (!mounted) return;
          final effectiveTotal =
              total > 0 ? total : (widget.release.assetSizeBytes ?? 0);
          setState(() {
            _receivedBytes = received;
            _totalBytes = effectiveTotal;
            _progress = effectiveTotal > 0
                ? (received / effectiveTotal).clamp(0.0, 1.0)
                : null;
          });
        },
      );

      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = 1.0;
        _downloadedFilePath = targetPath;
        _statusMessage = 'Download concluído! Abrindo instalador...';
      });

      await _triggerInstall(targetPath);
    } on DioException catch (err) {
      if (!mounted) return;
      if (CancelToken.isCancel(err)) {
        setState(() {
          _downloading = false;
          _progress = null;
          _statusMessage = null;
        });
        return;
      }
      setState(() {
        _downloading = false;
        _progress = null;
        _statusMessage = 'Falha ao baixar direto no app. Tente novamente.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = null;
        _statusMessage = 'Erro ao baixar a atualização.';
      });
    }
  }

  Future<void> _triggerInstall(String filePath) async {
    final result = await NativeAndroidBridge.installApk(filePath);
    if (!mounted) return;

    if (result == ApkInstallResult.started) {
      Navigator.of(context).pop();
      return;
    }

    if (result == ApkInstallResult.needsPermission) {
      setState(() {
        _statusMessage =
            'Ative "Permitir desta fonte" nas configurações e volte para tocar em Instalar agora.';
      });
      return;
    }

    setState(() {
      _statusMessage = 'Não foi possível abrir o instalador nativo.';
    });
  }

  Future<void> _openExternalFallback() async {
    setState(() => _downloading = true);
    try {
      final primaryUri = Uri.parse(widget.release.downloadUrl);
      var launched = await launchUrl(
        primaryUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && widget.release.downloadUrl != widget.release.htmlUrl) {
        launched = await launchUrl(
          Uri.parse(widget.release.htmlUrl),
          mode: LaunchMode.externalApplication,
        );
      }
      if (!mounted) return;
      if (launched) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _downloading = false;
          _statusMessage = 'Não foi possível abrir o link da atualização.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _statusMessage = 'Erro ao iniciar o download.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final np = context.npColors;
    final highlights = _parseReleaseHighlights(widget.release.body);
    final sizeText = widget.release.formattedAssetSize;
    final maxHeight = MediaQuery.of(context).size.height * 0.8;
    final percentText = _progress != null
        ? '${(_progress! * 100).round()}%'
        : '';

    return Dialog(
      backgroundColor: np.sheetSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusSheet),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 440, maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: np.liveGreenContainer,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(
                      Icons.system_update_rounded,
                      color: np.liveGreen,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nova versão disponível!',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
                              ? 'Baixe o novo IPA nas Releases para atualizar no iPhone.'
                              : 'Atualize direto por aqui, sem abrir o navegador.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: np.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: np.cardSurface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: np.cardSurfaceElevated,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusPill),
                          ),
                          child: Text(
                            'v${widget.currentVersion}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: np.mutedText,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: np.liveGreen,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: np.liveGreenContainer,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusPill),
                          ),
                          child: Text(
                            'v${widget.release.version}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: np.liveGreen,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (sizeText != null)
                      Text(
                        sizeText,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: np.mutedText,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
              if (highlights.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'O QUE MUDOU',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: np.mutedText,
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: np.cardSurface,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusCard),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: highlights
                            .map(
                              (item) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 5),
                                      child: Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: np.liveGreen,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        item,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                ),
              ],
              if (_downloading || _statusMessage != null) ...[
                const SizedBox(height: 14),
                if (_downloading) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _totalBytes > 0
                              ? 'Baixando · ${_formatMb(_receivedBytes)} de ${_formatMb(_totalBytes)}'
                              : 'Baixando atualização...',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: np.mutedText,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (percentText.isNotEmpty)
                        Text(
                          percentText,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: np.liveGreen,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                    child: LinearProgressIndicator(
                      value: _progress,
                      minHeight: 7,
                      backgroundColor: np.cardSurfaceElevated,
                      valueColor: AlwaysStoppedAnimation<Color>(np.liveGreen),
                    ),
                  ),
                ] else if (_statusMessage != null)
                  Text(
                    _statusMessage!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: np.amber,
                    ),
                  ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: NoPontoColors.accentGreen,
                    foregroundColor: const Color(0xFF051B10),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _downloading ? null : _startUpdateFlow,
                  icon: _downloading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Color(0xFF051B10),
                          ),
                        )
                      : Icon(
                          _downloadedFilePath != null
                              ? Icons.install_mobile_rounded
                              : Icons.download_rounded,
                          size: 20,
                        ),
                  label: Text(
                    _downloading
                        ? 'Baixando...'
                        : _downloadedFilePath != null
                            ? 'Instalar agora'
                            : 'Baixar nova versão',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.spaceEvenly,
                spacing: 8,
                children: [
                  if (_downloading)
                    TextButton(
                      onPressed: () => _cancelToken?.cancel(),
                      child: Text(
                        'Cancelar download',
                        style: TextStyle(
                          color: np.mutedText,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else ...[
                    TextButton(
                      onPressed: () {
                        widget.onSkipVersion();
                        Navigator.of(context).pop();
                      },
                      child: Text(
                        'Ignorar versão',
                        style: TextStyle(
                          color: np.mutedText,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        'Depois',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
