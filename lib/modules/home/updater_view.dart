import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:oasx/api/update_info_model.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/translation/i18n_content.dart';

class UpdaterView extends StatefulWidget {
  const UpdaterView({
    super.key,
    this.loadInfo,
    this.executeUpdate,
    this.loadStatus,
  });

  final Future<UpdateInfoModel> Function()? loadInfo;
  final Future<UpdateInfoModel> Function()? executeUpdate;
  final Future<UpdateInfoModel> Function()? loadStatus;

  @override
  State<UpdaterView> createState() => _UpdaterViewState();
}

class _UpdaterViewState extends State<UpdaterView> {
  UpdateInfoModel? _data;
  bool _busy = false;
  bool _polling = false;
  Timer? _restartTimer;
  int _restartAttempts = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _restartTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await (widget.loadInfo ?? ApiClient().getUpdateInfo)();
      if (!mounted) return;
      setState(() => _data = data);
      if (data.restartRequired) _waitForRestart();
    } catch (error) {
      if (mounted) {
        setState(
          () => _data = UpdateInfoModel(state: 'error', error: '$error'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _execute() async {
    if (_busy || _data?.canUpdate != true) return;
    setState(() => _busy = true);
    try {
      final result =
          await (widget.executeUpdate ?? ApiClient().getExecuteUpdate)();
      if (!mounted) return;
      setState(() => _data = result);
      if (result.restartRequired) _waitForRestart();
    } catch (error) {
      if (mounted) {
        setState(
          () => _data = UpdateInfoModel(state: 'error', error: '$error'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _waitForRestart() {
    _restartTimer?.cancel();
    _restartAttempts = 0;
    _restartTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _checkRestart(),
    );
  }

  Future<void> _checkRestart() async {
    if (_polling || !mounted) return;
    _polling = true;
    try {
      final status = await (widget.loadStatus ?? ApiClient().getUpdateStatus)();
      if (!mounted) return;
      if (!status.hasError && !status.restartRequired) {
        _restartTimer?.cancel();
        await _refresh();
      }
    } catch (_) {
      // Keep the successful update result visible while the backend restarts.
    } finally {
      _polling = false;
      if (++_restartAttempts >= 30) _restartTimer?.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 10),
          Text(data?.statusText ?? '正在检查更新'),
          if (data != null && data.branch.isNotEmpty)
            Text('${I18n.currentBranch.tr}: ${data.branch}'),
          Wrap(
            spacing: 12,
            children: [
              TextButton(
                onPressed: _busy ? null : _refresh,
                child: const Text('刷新更新信息'),
              ),
              TextButton(
                onPressed: !_busy && data?.canUpdate == true ? _execute : null,
                child: Text(I18n.executeUpdate.tr),
              ),
            ],
          ),
          if (data != null) ...[
            if (data.currentCommit.isNotEmpty || data.latestCommit.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Table(
                  border: tableBorder,
                  columnWidths: columnWidths,
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: [
                    differHead(context),
                    if (data.currentCommit.isNotEmpty)
                      genTableRow(
                        data.currentCommit,
                        differ: true,
                        localRepo: true,
                      ),
                    if (data.latestCommit.isNotEmpty)
                      genTableRow(data.latestCommit, differ: true),
                  ],
                ),
              ),
            if (data.commit.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                I18n.detailedSubmissionHistory.tr,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Table(
                  border: tableBorder,
                  columnWidths: historyColumnWidths,
                  children: submitHistoryData(data, context),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  String sha1(String data) {
    return data.length > 7 ? data.substring(0, 7) : data;
  }

  TableRow genTableRow(
    List<String> data, {
    bool differ = false,
    bool localRepo = false,
  }) {
    return TableRow(
      children: [
        Text(sha1(data[0])).paddingAll(10),
        Text(data[1]).paddingAll(10),
        Text(
          data[2],
          overflow: TextOverflow.ellipsis,
          maxLines: 2,
        ).paddingAll(10),
        Text(
          data[3],
          overflow: TextOverflow.ellipsis,
          maxLines: 2,
        ).paddingAll(10),
        if (differ)
          localRepo
              ? Text(I18n.localRepo.tr).paddingAll(10)
              : Text(I18n.remoteRepo.tr).paddingAll(10),
      ],
    );
  }

  TableBorder get tableBorder =>
      TableBorder.all(color: Colors.grey, width: 1, style: BorderStyle.solid);

  Map<int, TableColumnWidth> get columnWidths => const {
    0: FixedColumnWidth(80.0),
    1: FixedColumnWidth(80.0),
    2: FixedColumnWidth(130.0),
    3: FixedColumnWidth(200.0),
    4: FixedColumnWidth(80.0),
  };

  Map<int, TableColumnWidth> get historyColumnWidths => const {
    0: FixedColumnWidth(80.0),
    1: FixedColumnWidth(80.0),
    2: FixedColumnWidth(130.0),
    3: FixedColumnWidth(280.0),
  };

  TableRow differHead(BuildContext context) => TableRow(
    children: [
      Text(
        'SHA1',
        style: Theme.of(context).textTheme.titleMedium,
      ).paddingAll(10),
      Text(
        I18n.author.tr,
        style: Theme.of(context).textTheme.titleMedium,
      ).paddingAll(10),
      Text(
        I18n.submitTime.tr,
        style: Theme.of(context).textTheme.titleMedium,
      ).paddingAll(10),
      Text(
        I18n.submitInfo.tr,
        style: Theme.of(context).textTheme.titleMedium,
      ).paddingAll(10),
      Text(
        'Repo',
        style: Theme.of(context).textTheme.titleMedium,
      ).paddingAll(10),
    ],
  );

  TableRow historyHead(BuildContext context) => TableRow(
    children: [
      Text(
        'SHA1',
        style: Theme.of(context).textTheme.titleMedium,
      ).paddingAll(10),
      Text(
        I18n.author.tr,
        style: Theme.of(context).textTheme.titleMedium,
      ).paddingAll(10),
      Text(
        I18n.submitTime.tr,
        style: Theme.of(context).textTheme.titleMedium,
      ).paddingAll(10),
      Text(
        I18n.submitInfo.tr,
        style: Theme.of(context).textTheme.titleMedium,
      ).paddingAll(10),
    ],
  );

  List<TableRow> submitHistoryData(UpdateInfoModel data, BuildContext context) {
    List<TableRow> result = data.commit
        .map((e) => genHistoryTableRow(e))
        .toList()
        .cast<TableRow>();
    result.insert(0, historyHead(context));
    return result;
  }

  TableRow genHistoryTableRow(List<String> data) {
    return TableRow(
      children: [
        Text(sha1(data[0])).paddingAll(10),
        Text(data[1]).paddingAll(10),
        Text(
          data[2],
          overflow: TextOverflow.ellipsis,
          maxLines: 2,
        ).paddingAll(10),
        Text(data[3]).paddingAll(10),
      ],
    );
  }
}
