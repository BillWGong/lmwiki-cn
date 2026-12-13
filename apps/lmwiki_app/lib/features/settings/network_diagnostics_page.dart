/// 网络诊断页：用户主动检测预置端点的 DNS / TCP / TLS / HTTP 延迟。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/network_diagnostics.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_detail_scaffold.dart';
import '../../design_system/components/states.dart';

class NetworkDiagnosticsPage extends StatefulWidget {
  const NetworkDiagnosticsPage({
    super.key,
    this.probe = const DartNetworkProbe(),
    this.endpoints = defaultEndpoints,
  });

  final NetworkProbe probe;
  final List<EndpointDefinition> endpoints;

  @override
  State<NetworkDiagnosticsPage> createState() => _NetworkDiagnosticsPageState();
}

class _NetworkDiagnosticsPageState extends State<NetworkDiagnosticsPage> {
  final Map<String, EndpointProbeResult> _results =
      <String, EndpointProbeResult>{};
  final Set<String> _checking = <String>{};
  bool _running = false;
  int _runId = 0;

  @override
  void dispose() {
    _runId += 1;
    super.dispose();
  }

  Future<void> _runAll() async {
    if (_running) return;
    final runId = ++_runId;
    setState(() => _running = true);
    try {
      for (var index = 0; index < widget.endpoints.length; index += 2) {
        final chunk = widget.endpoints.skip(index).take(2).toList();
        final results = await Future.wait(
          chunk.map((EndpointDefinition endpoint) => _probe(endpoint)),
        );
        if (!mounted || runId != _runId) return;
        setState(() {
          for (final result in results) {
            _results[result.endpoint.id] = result;
          }
        });
      }
    } finally {
      if (mounted && runId == _runId) {
        setState(() => _running = false);
      }
    }
  }

  Future<EndpointProbeResult> _probe(EndpointDefinition endpoint) async {
    setState(() => _checking.add(endpoint.id));
    try {
      return await widget.probe.check(endpoint);
    } finally {
      if (mounted) setState(() => _checking.remove(endpoint.id));
    }
  }

  Future<void> _checkOne(EndpointDefinition endpoint) async {
    if (_checking.contains(endpoint.id)) return;
    final result = await _probe(endpoint);
    if (!mounted) return;
    setState(() => _results[endpoint.id] = result);
  }

  Future<void> _copyReport() async {
    final ordered = <EndpointProbeResult>[
      for (final endpoint in widget.endpoints)
        if (_results[endpoint.id] != null) _results[endpoint.id]!,
    ];
    if (ordered.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先检测至少一个节点。')),
      );
      return;
    }
    await Clipboard.setData(
      ClipboardData(text: buildDiagnosticsReport(ordered)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制脱敏诊断报告。')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AppDetailScaffold(
      title: '网络诊断',
      fallbackLocation: '/settings',
      actions: <Widget>[
        IconButton(
          tooltip: '复制脱敏报告',
          icon: const Icon(Icons.copy_all_outlined, size: 20),
          onPressed: _copyReport,
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              14,
              AppSpacing.page,
              AppSpacing.md,
            ),
            child: Text(
              '只检测应用实际依赖的预置站点；DNS、TCP、TLS 与 HTTP 均为真实执行，'
              '不显示模拟延迟。诊断请求不计入每日阅读预算，也不读取账号或 Cookie。',
              style: context.text.caption.copyWith(
                color: colors.inkSecondary,
                height: 1.6,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Row(
              children: <Widget>[
                FilledButton.icon(
                  onPressed: _running ? null : _runAll,
                  icon: _running
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.network_check, size: 16),
                  label: Text(_running ? '检测中…' : '检测全部'),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  _results.isEmpty
                      ? '尚未检测'
                      : '已检测 ${_results.length}/${widget.endpoints.length}',
                  style: context.text.micro.copyWith(
                    color: colors.inkTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (widget.endpoints.isEmpty)
            const EmptyState(
              icon: Icons.hub_outlined,
              title: '未配置端点',
              hint: '当前版本没有可诊断的服务端点。',
            )
          else
            for (final endpoint in widget.endpoints)
              _EndpointTile(
                endpoint: endpoint,
                result: _results[endpoint.id],
                checking: _checking.contains(endpoint.id),
                onCheck: () => _checkOne(endpoint),
              ),
        ],
      ),
    );
  }
}

class _EndpointTile extends StatefulWidget {
  const _EndpointTile({
    required this.endpoint,
    required this.result,
    required this.checking,
    required this.onCheck,
  });

  final EndpointDefinition endpoint;
  final EndpointProbeResult? result;
  final bool checking;
  final VoidCallback onCheck;

  @override
  State<_EndpointTile> createState() => _EndpointTileState();
}

class _EndpointTileState extends State<_EndpointTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final result = widget.result;
    final statusColor = result == null
        ? colors.inkTertiary
        : result.ok
        ? colors.success
        : colors.danger;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                12,
                AppSpacing.sm,
                12,
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    _iconOf(widget.endpoint.kind),
                    size: 18,
                    color: colors.inkSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          widget.endpoint.name,
                          style: context.text.caption.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          widget.endpoint.host,
                          style: context.text.micro.copyWith(
                            color: colors.inkTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.checking)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Text(
                      result?.statusLabel ?? '未检测',
                      style: context.text.micro.copyWith(color: statusColor),
                    ),
                  if (result?.totalMs != null) ...<Widget>[
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      '${result!.totalMs}ms',
                      style: context.text.mono.copyWith(
                        fontSize: 11,
                        color: colors.inkSecondary,
                      ),
                    ),
                  ],
                  IconButton(
                    tooltip: '检测这个节点',
                    icon: const Icon(Icons.refresh, size: 17),
                    onPressed: widget.checking ? null : widget.onCheck,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded && result != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page + 28,
                0,
                AppSpacing.page,
                AppSpacing.md,
              ),
              child: Column(
                children: <Widget>[
                  _DetailRow(label: 'DNS', value: _ms(result.dnsMs)),
                  _DetailRow(label: 'TCP', value: _ms(result.tcpMs)),
                  _DetailRow(label: 'TLS', value: _ms(result.tlsMs)),
                  _DetailRow(label: 'TTFB', value: _ms(result.ttfbMs)),
                  _DetailRow(label: '总耗时', value: _ms(result.totalMs)),
                  _DetailRow(
                    label: 'HTTP',
                    value: result.statusCode?.toString() ?? '—',
                  ),
                  if (result.error != null)
                    _DetailRow(label: '错误', value: result.error!),
                  _DetailRow(
                    label: '检测时间',
                    value: _time(result.checkedAt),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static IconData _iconOf(EndpointKind kind) => switch (kind) {
    EndpointKind.wiki => Icons.public,
    EndpointKind.account => Icons.account_circle_outlined,
    EndpointKind.media => Icons.image_outlined,
    EndpointKind.player => Icons.play_circle_outline,
    EndpointKind.admin => Icons.dns_outlined,
  };

  static String _ms(int? value) => value == null ? '—' : '${value}ms';

  static String _time(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final second = local.second.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute:$second';
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 70,
            child: Text(
              label,
              style: context.text.micro.copyWith(
                color: context.colors.inkTertiary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: context.text.micro.copyWith(color: context.colors.ink),
            ),
          ),
        ],
      ),
    );
  }
}
