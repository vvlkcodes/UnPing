import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import 'core/notifications/notification_bridge.dart';
import 'core/ai/gemini_reply_service.dart';
import 'widgets/smart_reply_info_card.dart';
import 'core/notifications/notification_classifier.dart';

void main() => runApp(const UnpingApp());

const Color midnight = Color(0xFF090B18);
const Color panel = Color(0xFF14182A);
const Color panelLight = Color(0xFF1B2035);
const Color purple = Color(0xFF8B5CF6);
const Color violet = Color(0xFFB49BFF);
const Color muted = Color(0xFF9299B2);
const Color highColor = Color(0xFFFF6B7A);
const Color mediumColor = Color(0xFFFFC36B);
const Color lowColor = Color(0xFF69D6B0);

class UnpingApp extends StatelessWidget {
  const UnpingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Unping',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: midnight,
        colorScheme: const ColorScheme.dark(primary: purple, surface: panel),
        useMaterial3: true,
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
        ),
      ),
      home: const DashboardScreen(),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  int _selectedTab = 0;
  List<NotificationItem> _items = [];
  bool _loading = true;
  StreamSubscription<NotificationItem>? _subscription;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadNotifications();
    _subscription = NotificationBridge.notificationStream.listen(
      _onNotification,
      onError: (_) {},
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadNotifications();
  }

  void _onNotification(NotificationItem item) {
    if (!mounted) return;
    setState(() {
      final key = item.key.trim();
      final existing = key.isEmpty
          ? _items
          : _items.where((old) => old.key != key);
      _items = deduplicateNotifications([item, ...existing]);
    });
  }

  Future<void> _loadNotifications() async {
    final requestVersion = ++_loadVersion;
    try {
      final items = await NotificationBridge.loadNotifications();
      if (!mounted || requestVersion != _loadVersion) return;
      setState(() {
        // Merge the database snapshot with live events received while it loaded.
        _items = deduplicateNotifications([...items, ..._items]);
        _loading = false;
      });
    } catch (error) {
      if (!mounted || requestVersion != _loadVersion) return;
      setState(() => _loading = false);
      _showMessage('Could not load notification history. Please refresh.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panelLight,
        title: const Text('Clear notification history?'),
        content: const Text(
          'This deletes the notification history saved by Unping. It does not dismiss alerts in their original apps.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Clear history'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await NotificationBridge.clearNotifications();
        if (!mounted) return;
        // Clear the in-memory snapshot as well as SQLite. The next read can then
        // merge only notifications that arrive after the clear action.
        ++_loadVersion;
        setState(() {
          _items = [];
          _loading = false;
        });
        await _loadNotifications();
        _showMessage('Unping history cleared.');
      } catch (error) {
        _showMessage('Could not clear history. Please try again.');
      }
    }
  }

  Future<void> _openItem(NotificationItem item) async {
    final opened = await NotificationBridge.openNotification(item.key);
    _showMessage(
      opened
          ? 'Opening ${item.appName}.'
          : 'This notification is no longer active on Android.',
    );
  }

  Future<void> _dismissItem(NotificationItem item) async {
    final dismissed = await NotificationBridge.dismissNotification(item.key);
    _showMessage(
      dismissed
          ? 'Notification dismissed from Android.'
          : 'This notification is no longer active.',
    );
  }

  Future<void> _snoozeItem(NotificationItem item) async {
    final snoozed = await NotificationBridge.snoozeNotification(item.key);
    _showMessage(
      snoozed
          ? 'Notification snoozed for one hour.'
          : 'This notification cannot be snoozed now.',
    );
  }

  Future<void> _suggestReply(NotificationItem item) async {
    final reply = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: panelLight,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => ReplySuggestionSheet(
        item: item,
        onConfigureAi: () {
          Navigator.of(sheetContext).pop();
          if (mounted) setState(() => _selectedTab = 3);
        },
      ),
    );
    if (reply == null || reply.trim().isEmpty) return;

    if (item.canReply) {
      final result = await NotificationBridge.sendInlineReplyDetailed(
        item.key,
        reply,
      );
      if (result.submitted) {
        _showMessage(
          'Reply submitted through ${item.appName}. Check the conversation to confirm delivery.',
        );
        return;
      }

      await Clipboard.setData(ClipboardData(text: reply));
      final opened = await NotificationBridge.openNotification(item.key);
      _showMessage(
        opened
            ? 'Direct reply unavailable (${result.status}). Reply copied; paste it into ${item.appName}.'
            : 'Direct reply unavailable (${result.status}). Reply copied; open ${item.appName} and paste it.',
      );
      return;
    }

    await Clipboard.setData(ClipboardData(text: reply));
    final opened = await NotificationBridge.openNotification(item.key);
    _showMessage(
      opened
          ? 'This notification has no Android reply action. Reply copied; paste it into ${item.appName}.'
          : 'This notification has no Android reply action. Reply copied; open ${item.appName} and paste it.',
    );
  }

  List<Widget> _pages() => [
    HomePage(
      items: _items,
      loading: _loading,
      onRefresh: _loadNotifications,
      onOpenInbox: () => setState(() => _selectedTab = 1),
      onOpenItem: _openItem,
      onDismiss: _dismissItem,
      onSnooze: _snoozeItem,
      onReply: _suggestReply,
    ),
    InboxPage(
      items: _items,
      loading: _loading,
      onRefresh: _loadNotifications,
      onOpenItem: _openItem,
      onDismiss: _dismissItem,
      onSnooze: _snoozeItem,
      onReply: _suggestReply,
    ),
    InsightsPage(items: _items),
    SettingsPage(
      itemCount: _items.length,
      onClearHistory: _clearHistory,
      onRefresh: _loadNotifications,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        return Scaffold(
          body: SafeArea(
            child: wide
                ? Row(
                    children: [
                      _AdaptiveRail(
                        selectedIndex: _selectedTab,
                        onSelected: (index) =>
                            setState(() => _selectedTab = index),
                      ),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: Colors.white10,
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            AppHeader(
                              wide: true,
                              onProfile: () => setState(() => _selectedTab = 3),
                              onSearch: () => setState(() => _selectedTab = 1),
                            ),
                            Expanded(
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 1180,
                                  ),
                                  child: IndexedStack(
                                    index: _selectedTab,
                                    children: _pages(),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      AppHeader(
                        wide: false,
                        onProfile: () => setState(() => _selectedTab = 3),
                        onSearch: () => setState(() => _selectedTab = 1),
                      ),
                      Expanded(
                        child: IndexedStack(
                          index: _selectedTab,
                          children: _pages(),
                        ),
                      ),
                    ],
                  ),
          ),
          bottomNavigationBar: wide
              ? null
              : SafeArea(
                  top: false,
                  child: NavigationBar(
                    height: 66,
                    backgroundColor: const Color(0xFF101426),
                    indicatorColor: purple.withValues(alpha: 0.20),
                    selectedIndex: _selectedTab,
                    onDestinationSelected: (index) =>
                        setState(() => _selectedTab = index),
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.grid_view_rounded),
                        selectedIcon: Icon(
                          Icons.grid_view_rounded,
                          color: violet,
                        ),
                        label: 'Home',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.inbox_outlined),
                        selectedIcon: Icon(Icons.inbox_rounded, color: violet),
                        label: 'Inbox',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.insights_outlined),
                        selectedIcon: Icon(
                          Icons.insights_rounded,
                          color: violet,
                        ),
                        label: 'Insights',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.tune_rounded),
                        selectedIcon: Icon(Icons.tune_rounded, color: violet),
                        label: 'Settings',
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

class _AdaptiveRail extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const _AdaptiveRail({required this.selectedIndex, required this.onSelected});

  static const entries = [
    (Icons.grid_view_rounded, 'Home'),
    (Icons.inbox_outlined, 'Inbox'),
    (Icons.insights_outlined, 'Insights'),
    (Icons.tune_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 86,
      child: ColoredBox(
        color: const Color(0xFF101426),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 14),
              child: Container(
                height: 46,
                width: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  gradient: const LinearGradient(
                    colors: [purple, Color(0xFF5940B8)],
                  ),
                ),
                child: const Icon(
                  Icons.notifications_active_rounded,
                  color: Colors.white,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(7, 2, 7, 12),
                children: [
                  for (var index = 0; index < entries.length; index++) ...[
                    _RailEntry(
                      icon: entries[index].$1,
                      label: entries[index].$2,
                      selected: selectedIndex == index,
                      onTap: () => onSelected(index),
                    ),
                    if (index != entries.length - 1) const SizedBox(height: 6),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RailEntry extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RailEntry({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? purple.withValues(alpha: 0.20) : Colors.transparent,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: selected ? violet : Colors.white70),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  color: selected ? Colors.white : muted,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppHeader extends StatelessWidget {
  final bool wide;
  final VoidCallback onProfile;
  final VoidCallback onSearch;

  const AppHeader({
    super.key,
    required this.wide,
    required this.onProfile,
    required this.onSearch,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(wide ? 28 : 18, 14, wide ? 28 : 18, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  height: 48,
                  width: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: const LinearGradient(
                      colors: [purple, Color(0xFF5940B8)],
                    ),
                  ),
                  child: const Icon(
                    Icons.notifications_active_rounded,
                    color: Colors.white,
                    size: 25,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'unping',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.7,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'LESS NOISE. MORE SIGNAL.',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 8,
                          color: muted,
                          letterSpacing: 1.05,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: panel,
                borderRadius: BorderRadius.circular(13),
                child: InkWell(
                  onTap: onSearch,
                  borderRadius: BorderRadius.circular(13),
                  child: const SizedBox(
                    height: 48,
                    width: 48,
                    child: Icon(Icons.search_rounded, color: muted, size: 24),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: panel,
                borderRadius: BorderRadius.circular(13),
                child: InkWell(
                  onTap: onProfile,
                  borderRadius: BorderRadius.circular(13),
                  child: const SizedBox(
                    height: 48,
                    width: 48,
                    child: Icon(
                      Icons.person_outline_rounded,
                      color: violet,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  final List<NotificationItem> items;
  final bool loading;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenInbox;
  final ValueChanged<NotificationItem> onOpenItem;
  final ValueChanged<NotificationItem> onDismiss;
  final ValueChanged<NotificationItem> onSnooze;
  final ValueChanged<NotificationItem> onReply;

  const HomePage({
    super.key,
    required this.items,
    required this.loading,
    required this.onRefresh,
    required this.onOpenInbox,
    required this.onOpenItem,
    required this.onDismiss,
    required this.onSnooze,
    required this.onReply,
  });

  @override
  Widget build(BuildContext context) {
    final high = _countByPriority(items, NotificationPriority.high);
    final medium = _countByPriority(items, NotificationPriority.medium);
    final low = _countByPriority(items, NotificationPriority.low);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wideContent = constraints.maxWidth >= 880;
        final horizontal = constraints.maxWidth >= 720 ? 28.0 : 18.0;

        final primary = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Your notifications,',
              style: TextStyle(color: muted, fontSize: 13),
            ),
            const Text(
              'under control.',
              style: TextStyle(
                fontSize: 28,
                height: 1.15,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.7,
              ),
            ),
            const SizedBox(height: 17),
            ActivityCard(total: items.length),
            const SizedBox(height: 14),
            NotificationAccessCard(),
            const SizedBox(height: 22),
            SectionHeading(
              title: 'Priority overview',
              action: 'View inbox',
              onAction: onOpenInbox,
            ),
            const SizedBox(height: 11),
            LayoutBuilder(
              builder: (context, cardConstraints) {
                final columns = cardConstraints.maxWidth < 360 ? 2 : 3;
                final cardWidth =
                    (cardConstraints.maxWidth - (columns - 1) * 9) / columns;
                return Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  children: [
                    SizedBox(
                      width: cardWidth,
                      child: PriorityCard(
                        label: 'High',
                        count: high.toString(),
                        detail: 'Needs attention',
                        color: highColor,
                        icon: Icons.priority_high_rounded,
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: PriorityCard(
                        label: 'Medium',
                        count: medium.toString(),
                        detail: 'Worth a look',
                        color: mediumColor,
                        icon: Icons.remove_rounded,
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: PriorityCard(
                        label: 'Low',
                        count: low.toString(),
                        detail: 'Can wait',
                        color: lowColor,
                        icon: Icons.south_rounded,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 22),
            SectionHeading(
              title: 'Recent notifications',
              action: 'See all',
              onAction: onOpenInbox,
            ),
            const SizedBox(height: 10),
            if (loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(22),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (items.isEmpty)
              const EmptyState(
                icon: Icons.notifications_none_rounded,
                title: 'Nothing to review yet',
                message: 'Once notification access is enabled, incoming alerts from your apps will appear here.',
              )
            else
              for (final item in items.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: NotificationTile(
                    item: item,
                    onOpen: () => onOpenItem(item),
                    onDismiss: () => onDismiss(item),
                    onSnooze: () => onSnooze(item),
                    onReply: () => onReply(item),
                  ),
                ),
          ],
        );

        const secondary = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SmartReplyInfoCard(),
            SizedBox(height: 14),
            PrivacyInfoCard(),
          ],
        );

        return RefreshIndicator(
          onRefresh: onRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(horizontal, 9, horizontal, 28),
            children: [
              if (wideContent)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: primary),
                    const SizedBox(width: 20),
                    Expanded(flex: 2, child: secondary),
                  ],
                )
              else ...[
                primary,
                const SizedBox(height: 16),
                secondary,
              ],
            ],
          ),
        );
      },
    );
  }
}

int _countByPriority(
  List<NotificationItem> items,
  NotificationPriority priority,
) {
  return items
      .where(
        (item) => NotificationClassifier.classify(item).priority == priority,
      )
      .length;
}

class ActivityCard extends StatelessWidget {
  final int total;
  const ActivityCard({super.key, required this.total});

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 430;
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'CAPTURED ON THIS DEVICE',
          style: TextStyle(
            color: Color(0xFFD0C4FF),
            fontSize: 9,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '$total ${total == 1 ? 'notification' : 'notifications'} saved',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'All accessible apps are considered.',
          style: TextStyle(color: Color(0xBFFFFFFF), fontSize: 11),
        ),
      ],
    );
    final icon = Container(
      height: 52,
      width: 52,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.auto_awesome_rounded,
        color: Color(0xFFD7C9FF),
        size: 26,
      ),
    );
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(21),
        gradient: const LinearGradient(
          colors: [Color(0xFF34256C), Color(0xFF1B2040)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: violet.withValues(alpha: 0.22)),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [copy, const SizedBox(height: 10), icon],
            )
          : Row(
              children: [
                Expanded(child: copy),
                const SizedBox(width: 8),
                icon,
              ],
            ),
    );
  }
}

class PriorityCard extends StatelessWidget {
  final String label;
  final String count;
  final String detail;
  final Color color;
  final IconData icon;

  const PriorityCard({
    super.key,
    required this.label,
    required this.count,
    required this.detail,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 134),
      padding: const EdgeInsets.fromLTRB(10, 12, 8, 11),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(height: 8),
          Text(
            count,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            detail,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 9),
          ),
        ],
      ),
    );
  }
}

class InboxPage extends StatefulWidget {
  final List<NotificationItem> items;
  final bool loading;
  final Future<void> Function() onRefresh;
  final ValueChanged<NotificationItem> onOpenItem;
  final ValueChanged<NotificationItem> onDismiss;
  final ValueChanged<NotificationItem> onSnooze;
  final ValueChanged<NotificationItem> onReply;

  const InboxPage({
    super.key,
    required this.items,
    required this.loading,
    required this.onRefresh,
    required this.onOpenItem,
    required this.onDismiss,
    required this.onSnooze,
    required this.onReply,
  });

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  final TextEditingController _searchController = TextEditingController();
  String _filter = 'All';
  bool _chronological = false;
  final Set<String> _expandedApps = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<NotificationItem> get _filtered {
    final query = _searchController.text.trim().toLowerCase();
    final recentCutoff = DateTime.now()
        .subtract(const Duration(days: 1))
        .millisecondsSinceEpoch;
    return widget.items.where((item) {
      final classification = NotificationClassifier.classify(item);
      final priorityMatches =
          _filter == 'All' ||
          (_filter == 'Recent' && item.postedAt >= recentCutoff) ||
          classification.priorityLabel == _filter;
      final text =
          '${item.appName} ${item.title} ${item.content} '
                  '${classification.category}'
              .toLowerCase();
      return priorityMatches && (query.isEmpty || text.contains(query));
    }).toList();
  }

  Map<String, List<NotificationItem>> get _groups {
    final groups = <String, List<NotificationItem>>{};
    for (final item in _filtered) {
      (groups[item.packageName.isEmpty ? item.appName : item.packageName] ??=
              [])
          .add(item);
    }
    for (final group in groups.values) {
      group.sort((a, b) => b.postedAt.compareTo(a.postedAt));
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 7, 18, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Smart inbox',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${widget.items.length} saved',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
              IconButton(
                onPressed: widget.onRefresh,
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search app, message or category',
              hintStyle: const TextStyle(color: muted, fontSize: 12),
              prefixIcon: const Icon(Icons.search_rounded, size: 19),
              filled: true,
              fillColor: panel,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 13,
                vertical: 11,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(height: 9),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            children: [
              for (final value in ['All', 'High', 'Medium', 'Low', 'Recent'])
                Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: ChoiceChip(
                    label: Text(value),
                    selected: _filter == value,
                    onSelected: (_) => setState(() => _filter = value),
                    selectedColor: purple.withValues(alpha: 0.30),
                    backgroundColor: panel,
                    side: BorderSide(
                      color: _filter == value ? violet : Colors.white10,
                    ),
                    labelStyle: TextStyle(
                      color: _filter == value ? Colors.white : muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 4, 18, 7),
          child: NotificationAccessCard(),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _chronological
                      ? 'Newest first across all apps'
                      : 'Grouped by application',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () =>
                    setState(() => _chronological = !_chronological),
                icon: Icon(
                  _chronological ? Icons.apps_rounded : Icons.schedule_rounded,
                  size: 15,
                ),
                label: Text(_chronological ? 'Group apps' : 'Timeline'),
              ),
            ],
          ),
        ),
        Expanded(
          child: widget.loading
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    const SizedBox(height: 32),
                    EmptyState(
                      icon: Icons.inbox_outlined,
                      title: widget.items.isEmpty
                          ? 'Your inbox is empty'
                          : 'No matching notifications',
                      message: widget.items.isEmpty
                          ? 'Enable notification access. New alerts will be stored locally and shown here.'
                          : 'Try another search or priority filter.',
                    ),
                  ],
                )
              : RefreshIndicator(
                  onRefresh: widget.onRefresh,
                  child: _chronological
                      ? ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
                          itemCount: items.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 9),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return NotificationTile(
                              item: item,
                              onOpen: () => widget.onOpenItem(item),
                              onDismiss: () => widget.onDismiss(item),
                              onSnooze: () => widget.onSnooze(item),
                              onReply: () => widget.onReply(item),
                            );
                          },
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
                          itemCount: _groups.length,
                          itemBuilder: (context, index) {
                            final entry = _groups.entries.elementAt(index);
                            final notifications = entry.value;
                            final first = notifications.first;
                            final expanded = _expandedApps.contains(entry.key);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: panel,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: Colors.white10),
                                ),
                                child: Column(
                                  children: [
                                    Material(
                                      color: panel,
                                      borderRadius: BorderRadius.circular(16),
                                      child: ListTile(
                                        onTap: () => setState(
                                          () => expanded
                                              ? _expandedApps.remove(entry.key)
                                              : _expandedApps.add(entry.key),
                                        ),
                                        leading: _AppAvatar(
                                          appName: first.appName,
                                        ),
                                        title: Text(
                                          first.appName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        subtitle: Text(
                                          '${notifications.length} notification${notifications.length == 1 ? '' : 's'}',
                                          style: const TextStyle(
                                            color: muted,
                                            fontSize: 11,
                                          ),
                                        ),
                                        trailing: Icon(
                                          expanded
                                              ? Icons.expand_less_rounded
                                              : Icons.expand_more_rounded,
                                          color: violet,
                                        ),
                                      ),
                                    ),
                                    if (expanded) ...[
                                      const Divider(
                                        height: 1,
                                        color: Colors.white10,
                                      ),
                                      for (final item in notifications)
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            8,
                                            8,
                                            8,
                                            0,
                                          ),
                                          child: NotificationTile(
                                            item: item,
                                            onOpen: () =>
                                                widget.onOpenItem(item),
                                            onDismiss: () =>
                                                widget.onDismiss(item),
                                            onSnooze: () =>
                                                widget.onSnooze(item),
                                            onReply: () => widget.onReply(item),
                                          ),
                                        ),
                                      const SizedBox(height: 8),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
        ),
      ],
    );
  }
}

class _AppAvatar extends StatelessWidget {
  const _AppAvatar({required this.appName});
  final String appName;
  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: purple.withValues(alpha: .18),
      borderRadius: BorderRadius.circular(12),
    ),
    alignment: Alignment.center,
    child: Text(
      appName.trim().isEmpty ? '?' : appName.trim()[0].toUpperCase(),
      style: const TextStyle(
        color: violet,
        fontWeight: FontWeight.w800,
        fontSize: 16,
      ),
    ),
  );
}

class NotificationTile extends StatelessWidget {
  final NotificationItem item;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;
  final VoidCallback onSnooze;
  final VoidCallback onReply;

  const NotificationTile({
    super.key,
    required this.item,
    required this.onOpen,
    required this.onDismiss,
    required this.onSnooze,
    required this.onReply,
  });

  @override
  Widget build(BuildContext context) {
    final classification = NotificationClassifier.classify(item);
    final priorityColor = switch (classification.priority) {
      NotificationPriority.high => highColor,
      NotificationPriority.medium => mediumColor,
      NotificationPriority.low => lowColor,
    };
    final time = item.postedAt > 0
        ? DateTime.fromMillisecondsSinceEpoch(item.postedAt).toLocal()
        : null;
    final timeText = time == null
        ? ''
        : '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 38,
                width: 38,
                decoration: BoxDecoration(
                  color: purple.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.notifications_rounded,
                  color: violet,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.appName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: violet,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (timeText.isNotEmpty)
                          Text(
                            timeText,
                            style: const TextStyle(color: muted, fontSize: 10),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (item.content.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.content,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: muted,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              _MetaChip(label: classification.category, color: violet),
              _MetaChip(
                label: classification.priorityLabel,
                color: priorityColor,
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            classification.reason,
            style: const TextStyle(color: muted, fontSize: 10, height: 1.35),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 0,
            children: [
              TextButton.icon(
                onPressed: onOpen,
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('Open'),
              ),
              TextButton.icon(
                onPressed: onSnooze,
                icon: const Icon(Icons.snooze_rounded, size: 15),
                label: const Text('Snooze'),
              ),
              TextButton.icon(
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded, size: 15),
                label: const Text('Dismiss'),
              ),
              if (SmartReplyAvailabilityPolicy.isEligible(item))
                TextButton.icon(
                  onPressed: onReply,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                  label: const Text('Smart reply'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final String label;
  final Color color;

  const _MetaChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class QuickReplySuggestions {
  static List<String> forNotification(NotificationItem item) {
    final text = '${item.title} ${item.content}'.toLowerCase();

    if (text.contains('thank')) {
      return ['You’re welcome!', 'Happy to help!', 'Anytime!'];
    }
    if (text.contains('meeting') ||
        text.contains('available') ||
        text.contains('free today')) {
      return [
        'Yes, that works for me.',
        'I’m not available right now.',
        'I’ll confirm shortly.',
      ];
    }
    if (text.contains('?') ||
        text.contains('can you') ||
        text.contains('could you')) {
      return [
        'Yes, absolutely.',
        'I’ll check and get back to you.',
        'Sorry, I can’t right now.',
      ];
    }
    if (text.contains('party') ||
        text.contains('invite') ||
        text.contains('come over')) {
      return [
        'Thanks for inviting me!',
        'I’ll try to make it.',
        'Sorry, I can’t make it this time.',
      ];
    }
    return [
      'Got it, thank you.',
      'Thanks for the update.',
      'I’ll get back to you shortly.',
    ];
  }
}

class ReplySuggestionSheet extends StatefulWidget {
  final NotificationItem item;
  final VoidCallback onConfigureAi;

  const ReplySuggestionSheet({
    super.key,
    required this.item,
    required this.onConfigureAi,
  });

  @override
  State<ReplySuggestionSheet> createState() => _ReplySuggestionSheetState();
}

class _ReplySuggestionSheetState extends State<ReplySuggestionSheet> {
  late List<String> _suggestions;
  bool _configured = false;
  bool _checkingConfiguration = true;
  bool _loading = false;
  String? _error;
  String _tone = 'Friendly';
  final TextEditingController _composerController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _suggestions = QuickReplySuggestions.forNotification(widget.item);
    _checkAiConfiguration();
  }

  Future<void> _checkAiConfiguration() async {
    try {
      final configured = await GeminiReplyService.isConfigured();
      if (!mounted) return;
      setState(() {
        _configured = configured;
        _checkingConfiguration = false;
      });
      if (configured) await _generateReplies();
    } catch (error) {
      if (mounted) {
        setState(() {
          _configured = false;
          _checkingConfiguration = false;
          _error = 'Could not load AI provider settings. Offline suggestions remain available.';
        });
      }
    }
  }

  @override
  void dispose() {
    _composerController.dispose();
    super.dispose();
  }

  Future<void> _generateReplies() async {
    if (!_configured || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final generated = await GeminiReplyService.generateReplies(
        widget.item,
        tone: _tone,
      );
      if (!mounted) return;
      setState(() {
        _suggestions = generated;
        _loading = false;
        _error = GeminiReplyService.lastGenerationWarning == null
            ? null
            : 'AI generation failed. Showing offline suggestions. ${GeminiReplyService.lastGenerationWarning}';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error is ReplyGenerationException ? error.message : 'AI reply generation failed. Offline suggestions are still available.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 24 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                height: 4,
                width: 38,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Super Reply',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                ),
                if (_configured)
                  IconButton(
                    tooltip: 'Regenerate',
                    onPressed: _loading ? null : _generateReplies,
                    icon: const Icon(Icons.refresh_rounded, color: violet),
                  ),
              ],
            ),
            Text(
              'For ${widget.item.appName} · ${widget.item.displayTitle}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: muted, fontSize: 11, height: 1.4),
            ),
            const SizedBox(height: 13),
            if (_configured) ...[
              const Text(
                'Choose a tone',
                style: TextStyle(
                  color: muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                children: [
                  for (final tone in [
                    'Friendly',
                    'Professional',
                    'Casual',
                    'Brief',
                    'Formal',
                  ])
                    ChoiceChip(
                      label: Text(tone),
                      selected: _tone == tone,
                      onSelected: _loading
                          ? null
                          : (selected) {
                              if (!selected || _tone == tone) return;
                              setState(() => _tone = tone);
                              _generateReplies();
                            },
                      selectedColor: purple.withValues(alpha: 0.30),
                      backgroundColor: panel,
                      side: BorderSide(
                        color: _tone == tone ? violet : Colors.white12,
                      ),
                      labelStyle: TextStyle(
                        color: _tone == tone ? Colors.white : muted,
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Column(
                  children: [
                    CircularProgressIndicator(strokeWidth: 2.5),
                    SizedBox(height: 9),
                    Text(
                      'Generating reply suggestions…',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: highColor.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: highColor.withValues(alpha: 0.20)),
                ),
                child: Text(
                  '$_error\nShowing offline suggestions below.',
                  style: const TextStyle(
                    color: muted,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 9),
            ],
            for (var index = 0; index < _suggestions.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _composerController.text = _suggestions[index];
                    _composerController.selection = TextSelection.collapsed(
                      offset: _composerController.text.length,
                    );
                  }),
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    side: const BorderSide(color: Colors.white12),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(child: Text(_suggestions[index])),
                      IconButton(
                        tooltip: 'Copy suggestion',
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await Clipboard.setData(
                            ClipboardData(text: _suggestions[index]),
                          );
                          if (mounted) {
                            messenger.showSnackBar(
                              const SnackBar(content: Text('Reply copied.')),
                            );
                          }
                        },
                        icon: const Icon(
                          Icons.copy_rounded,
                          size: 16,
                          color: violet,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 4),
            TextField(
              controller: _composerController,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Write a custom reply',
                filled: true,
                fillColor: midnight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Colors.white12),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final reply = _composerController.text.trim();
                      if (reply.isEmpty) return;
                      final messenger = ScaffoldMessenger.of(context);
                      await Clipboard.setData(ClipboardData(text: reply));
                      if (mounted) {
                        messenger.showSnackBar(
                          const SnackBar(content: Text('Reply copied.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy'),
                  ),
                  FilledButton.icon(
                    onPressed: () {
                      final reply = _composerController.text.trim();
                      if (reply.isNotEmpty) Navigator.pop(context, reply);
                    },
                    icon: const Icon(Icons.send_rounded, size: 16),
                    label: const Text('Send'),
                  ),
                ],
              ),
            ),
            if (_checkingConfiguration)
              const Text(
                'Checking AI settings…',
                style: TextStyle(color: muted, fontSize: 10),
              )
            else if (!_configured) ...[
              const Text(
                'Offline suggestions are available now. Connect Gemini in Settings for contextual AI-generated replies.',
                style: TextStyle(color: muted, fontSize: 10, height: 1.45),
              ),
              TextButton.icon(
                onPressed: widget.onConfigureAi,
                icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                label: const Text('Set up AI replies'),
              ),
            ] else
              Text(
                _error == null
                    ? 'AI suggestions are generated only when you open this sheet. Review and choose one before anything is sent.'
                    : 'AI generation failed. You can still use the offline suggestions above.',
                style: const TextStyle(color: muted, fontSize: 10, height: 1.4),
              ),
            const SizedBox(height: 4),
            Text(
              widget.item.canReply
                  ? 'Tap a suggestion to submit it through the app’s active Android reply action.'
                  : 'No inline reply action is exposed by this notification. Suggestions will be copied and the original app opened.',
              style: const TextStyle(color: violet, fontSize: 10, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class InsightsPage extends StatelessWidget {
  final List<NotificationItem> items;

  const InsightsPage({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    final categoryCounts = <String, int>{};
    final appCounts = <String, int>{};
    for (final item in items) {
      final category = NotificationClassifier.classify(item).category;
      categoryCounts[category] = (categoryCounts[category] ?? 0) + 1;
      appCounts[item.appName] = (appCounts[item.appName] ?? 0) + 1;
    }
    final categories = categoryCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final apps = appCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
      children: [
        const Text(
          'Insights',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 5),
        const Text(
          'A snapshot of notification activity saved on this device.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 17),
        Row(
          children: [
            Expanded(
              child: _InsightStat(
                label: 'Total saved',
                value: items.length.toString(),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: _InsightStat(
                label: 'High priority',
                value: _countByPriority(
                  items,
                  NotificationPriority.high,
                ).toString(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _InsightListCard(
          title: 'By category',
          icon: Icons.category_outlined,
          entries: categories,
        ),
        const SizedBox(height: 13),
        _InsightListCard(
          title: 'Top apps',
          icon: Icons.apps_rounded,
          entries: apps.take(8).toList(),
        ),
        const SizedBox(height: 12),
        const Text(
          'Insights are calculated locally from the notification history retained by Unping.',
          style: TextStyle(color: muted, fontSize: 10),
        ),
      ],
    );
  }
}

class _InsightStat extends StatelessWidget {
  final String label;
  final String value;

  const _InsightStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: muted, fontSize: 11)),
        ],
      ),
    );
  }
}

class _InsightListCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<MapEntry<String, int>> entries;

  const _InsightListCard({
    required this.title,
    required this.icon,
    required this.entries,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: violet, size: 18),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            const Text(
              'No notification data yet.',
              style: TextStyle(color: muted, fontSize: 11),
            )
          else
            for (final entry in entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Text(
                      entry.value.toString(),
                      style: const TextStyle(
                        color: violet,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  final int itemCount;
  final VoidCallback onClearHistory;
  final Future<void> Function() onRefresh;

  const SettingsPage({
    super.key,
    required this.itemCount,
    required this.onClearHistory,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
      children: [
        const Text(
          'Settings',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 5),
        const Text(
          'Permissions, privacy and local data.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 17),
        const NotificationAccessCard(),
        const SizedBox(height: 13),
        const GeminiSettingsCard(),
        const SizedBox(height: 13),
        const PrivacyInfoCard(),
        const SizedBox(height: 13),
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: panel,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            children: [
              const Icon(Icons.storage_outlined, color: violet),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Local notification history',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '$itemCount records currently stored',
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: itemCount == 0 ? null : onClearHistory,
                child: const Text('Clear'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Notification classification remains on-device. Super Reply can use Gemini only after you enable cloud AI and choose a notification. Core history stays in the local database.',
          style: TextStyle(color: muted, fontSize: 10, height: 1.5),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh_rounded, size: 17),
          label: const Text('Refresh app status'),
        ),
      ],
    );
  }
}

class NotificationAccessCard extends StatefulWidget {
  const NotificationAccessCard({super.key});

  @override
  State<NotificationAccessCard> createState() => _NotificationAccessCardState();
}

class _NotificationAccessCardState extends State<NotificationAccessCard>
    with WidgetsBindingObserver {
  bool? _hasAccess;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final access = await NotificationBridge.hasAccess();
    if (mounted) setState(() => _hasAccess = access);
  }

  Future<void> _openSettings() async {
    setState(() => _opening = true);
    await NotificationBridge.openAccessSettings();
    if (mounted) setState(() => _opening = false);
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 430;
    final granted = _hasAccess == true;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: granted
              ? lowColor.withValues(alpha: 0.35)
              : violet.withValues(alpha: 0.30),
        ),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _accessIcon(granted),
                const SizedBox(height: 10),
                _accessCopy(granted),
                const SizedBox(height: 4),
                _accessAction(granted),
              ],
            )
          : Row(
              children: [
                _accessIcon(granted),
                const SizedBox(width: 11),
                Expanded(child: _accessCopy(granted)),
                const SizedBox(width: 6),
                _accessAction(granted),
              ],
            ),
    );
  }

  Widget _accessIcon(bool granted) => Container(
    height: 40,
    width: 40,
    decoration: BoxDecoration(
      color: (granted ? lowColor : violet).withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(
      granted ? Icons.verified_rounded : Icons.notifications_active,
      color: granted ? lowColor : violet,
    ),
  );

  Widget _accessCopy(bool granted) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        _hasAccess == null
            ? 'Checking notification access…'
            : granted
            ? 'Notification access enabled'
            : 'Connect your notifications',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 4),
      Text(
        granted
            ? 'Unping can read notification titles, sender names and message previews exposed by Android. History is stored locally; cloud AI is separate and requires provider-specific consent.'
            : 'Enable access to capture alerts from your apps.',
        style: const TextStyle(color: muted, fontSize: 10, height: 1.35),
      ),
    ],
  );

  Widget _accessAction(bool granted) => _hasAccess == null
      ? const SizedBox(
          height: 17,
          width: 17,
          child: CircularProgressIndicator(strokeWidth: 2),
        )
      : TextButton(
          onPressed: _opening ? null : _openSettings,
          child: Text(
            granted ? 'Settings' : 'Enable',
            style: const TextStyle(color: violet, fontWeight: FontWeight.w700),
          ),
        );
}

class GeminiSettingsCard extends StatefulWidget {
  const GeminiSettingsCard({super.key});

  @override
  State<GeminiSettingsCard> createState() => _GeminiSettingsCardState();
}

class _GeminiSettingsCardState extends State<GeminiSettingsCard> {
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _baseUrlController = TextEditingController();
  String _provider = 'groq';
  bool _consent = false;
  bool _configured = false;
  bool _keyStored = false;
  bool _busy = true;
  bool _testing = false;
  bool _showKey = false;
  String? _status;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _keyController.dispose();
    _modelController.dispose();
    _baseUrlController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final selected = await GeminiReplyService.selectedProvider();
      final values = await Future.wait([
        NotificationBridge.hasCloudAiConsent(),
        NotificationBridge.hasProviderApiKey(selected),
        NotificationBridge.getProviderModel(selected),
        NotificationBridge.getProviderBaseUrl(selected),
      ]);
      if (!mounted) return;
      setState(() {
        _provider = selected;
        _consent = values[0] as bool;
        _keyStored = values[1] as bool;
        _configured = _consent && _keyStored;
        _modelController.text =
            (values[2] as String?) ?? _defaultModelFor(selected);
        _baseUrlController.text =
            (values[3] as String?) ?? _defaultUrlFor(selected);
        _busy = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = 'Could not load AI settings on this device.';
          _statusIsError = true;
        });
      }
    }
  }

  String _defaultModelFor(String id) => switch (id) {
    'gemini' => 'gemini-3.8-flash',
    'openrouter' => 'openai/gpt-oss-20b',
    _ => 'openai/gpt-oss-20b',
  };

  String _defaultUrlFor(String id) => switch (id) {
    'gemini' => 'https://generativelanguage.googleapis.com/v1beta/models',
    'openrouter' => 'https://openrouter.ai/api/v1',
    _ => 'https://api.groq.com/openai/v1',
  };

  Future<void> _changeProvider(String? id) async {
    if (id == null || id == _provider) return;
    try {
      await GeminiReplyService.selectProvider(id);
      await NotificationBridge.setCloudAiConsent(false);
      final consent = await NotificationBridge.hasProviderConsent(id);
      final keyExists = await NotificationBridge.hasProviderApiKey(id);
      final model = await NotificationBridge.getProviderModel(id);
      final url = await NotificationBridge.getProviderBaseUrl(id);
      if (!mounted) return;
      setState(() {
        _provider = id;
        _consent = consent;
        _keyStored = keyExists;
        _configured = consent && keyExists;
        _modelController.text = model ?? _defaultModelFor(id);
        _baseUrlController.text = url ?? _defaultUrlFor(id);
        _status = null;
        _keyController.clear();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _status = 'Could not switch AI provider. Please try again.';
        _statusIsError = true;
      });
    }
  }

  Future<void> _saveProviderOptions() async {
    await NotificationBridge.setProviderModel(
      _provider,
      _modelController.text.trim(),
    );
    if (_provider != 'gemini') {
      await NotificationBridge.setProviderBaseUrl(
        _provider,
        _baseUrlController.text.trim(),
      );
    }
  }

  Future<void> _onConsentChanged(bool accepted) async {
    setState(() {
      _consent = accepted;
      _configured = accepted && _keyStored;
      _status = null;
    });
    try {
      await NotificationBridge.setProviderConsent(_provider, accepted);
      await NotificationBridge.setCloudAiConsent(accepted);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _consent = !accepted;
        _configured = !accepted && _keyStored;
        _status = 'Could not update the privacy setting: $error';
        _statusIsError = true;
      });
    }
  }

  Future<void> _save() async {
    final key = _keyController.text.trim();
    if (!_consent) {
      setState(() {
        _status = 'Please accept the cloud AI privacy notice before enabling cloud AI.';
        _statusIsError = true;
      });
      return;
    }
    if (key.isEmpty && !_keyStored) {
      setState(() {
        _status = 'Paste your ${_providerLabel(_provider)} API key first.';
        _statusIsError = true;
      });
      return;
    }

    if (key.isEmpty && _keyStored) {
      try {
        await _saveProviderOptions();
        await NotificationBridge.setProviderConsent(_provider, true);
        await NotificationBridge.setCloudAiConsent(true);
        if (!mounted) return;
        setState(() {
          _configured = true;
          _status =
              '${_providerLabel(_provider)} is enabled again. Your saved key was retained.';
          _statusIsError = false;
        });
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _status = error.toString();
          _statusIsError = true;
        });
      }
      return;
    }

    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await _saveProviderOptions();
      await GeminiReplyService.saveConfiguration(key);
      _keyController.clear();
      if (!mounted) return;
      setState(() {
        _keyStored = true;
        _configured = true;
        _busy = false;
        _status =
            '${_providerLabel(_provider)} is connected. Your API key is encrypted on this device.';
        _statusIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = error.toString();
        _statusIsError = true;
      });
    }
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _status = null;
    });
    try {
      await GeminiReplyService.testConnection();
      if (!mounted) return;
      setState(() {
        _testing = false;
        _status =
            'Generation test succeeded. ${_providerLabel(_provider)} Super Reply is ready.';
        _statusIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _status = error.toString();
        _statusIsError = true;
      });
    }
  }

  Future<void> _remove() async {
    setState(() => _busy = true);
    try {
      await GeminiReplyService.clearConfiguration();
      if (!mounted) return;
      setState(() {
        _configured = false;
        _keyStored = false;
        _consent = false;
        _keyController.clear();
        _busy = false;
        _status =
            '${_providerLabel(_provider)} key removed and cloud AI disabled.';
        _statusIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = error.toString();
        _statusIsError = true;
      });
    }
  }

  String _providerLabel(String id) => switch (id) {
    'gemini' => 'Gemini',
    'openrouter' => 'OpenRouter',
    _ => 'Groq',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: violet.withValues(alpha: 0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 38,
                width: 38,
                decoration: BoxDecoration(
                  color: purple.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: violet),
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Super Reply · AI provider',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Context-aware replies in your chosen tone',
                      style: TextStyle(color: muted, fontSize: 10),
                    ),
                  ],
                ),
              ),
              if (_configured)
                const Icon(Icons.verified_rounded, color: lowColor, size: 19),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Unping sends only the notification you choose to reply to. It does not send your full inbox or run AI in the background. Authentication secrets are filtered and common identifiers are redacted, but redaction is not guaranteed. Test generation uses provider quota and may be billed.',
            style: TextStyle(color: muted, fontSize: 11, height: 1.45),
          ),
          const SizedBox(height: 9),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: mediumColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Text(
              'Privacy and cost: provider free tiers have changing quotas and may use submitted prompts under their own terms. Paid usage may be billed. Do not send bank alerts, passwords or confidential conversations; redaction is not guaranteed.',
              style: TextStyle(color: mediumColor, fontSize: 10, height: 1.45),
            ),
          ),
          const SizedBox(height: 7),
          Material(
            color: panel,
            child: CheckboxListTile(
              value: _consent,
              onChanged: _busy || _testing
                  ? null
                  : (value) => _onConsentChanged(value ?? false),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: violet,
              title: const Text(
                'I agree to send selected, redacted message text to the selected AI provider. Provider terms, retention and pricing apply.',
                style: TextStyle(fontSize: 10, height: 1.35),
              ),
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _provider,
            decoration: const InputDecoration(labelText: 'AI provider'),
            items: const [
              DropdownMenuItem(
                value: 'groq',
                child: Text('Groq (recommended)'),
              ),
              DropdownMenuItem(value: 'gemini', child: Text('Google Gemini')),
              DropdownMenuItem(value: 'openrouter', child: Text('OpenRouter')),
            ],
            onChanged: _busy || _testing ? null : _changeProvider,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _modelController,
            decoration: const InputDecoration(labelText: 'Model ID'),
          ),
          if (_provider != 'gemini') ...[
            const SizedBox(height: 8),
            TextField(
              controller: _baseUrlController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'OpenAI-compatible base URL',
              ),
            ),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: _keyController,
            obscureText: !_showKey,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.visiblePassword,
            decoration: InputDecoration(
              hintText: _configured
                  ? 'Enter a new API key to replace'
                  : 'Paste ${_providerLabel(_provider)} API key',
              hintStyle: const TextStyle(color: muted, fontSize: 11),
              filled: true,
              fillColor: midnight,
              prefixIcon: const Icon(Icons.key_rounded, size: 18),
              suffixIcon: IconButton(
                tooltip: _showKey ? 'Hide key' : 'Show key',
                onPressed: () => setState(() => _showKey = !_showKey),
                icon: Icon(
                  _showKey ? Icons.visibility_off : Icons.visibility,
                  size: 18,
                ),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => NotificationBridge.openExternalUrl(
                      _provider == 'gemini'
                          ? 'https://aistudio.google.com/app/apikey'
                          : _provider == 'openrouter'
                          ? 'https://openrouter.ai/keys'
                          : 'https://console.groq.com/keys',
                    ),
              icon: const Icon(Icons.open_in_new_rounded, size: 14),
              label: Text('Get a ${_providerLabel(_provider)} API key'),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _busy || _testing ? null : _save,
                icon: const Icon(Icons.lock_outline_rounded, size: 16),
                label: Text(_configured ? 'Save new key' : 'Save & enable'),
              ),
              if (_configured)
                OutlinedButton.icon(
                  onPressed: _busy || _testing ? null : _test,
                  icon: _testing
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi_tethering_rounded, size: 16),
                  label: const Text('Test generation'),
                ),
              if (_keyStored)
                TextButton(
                  onPressed: _busy || _testing ? null : _remove,
                  child: const Text('Remove key'),
                ),
            ],
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (_status != null) ...[
            const SizedBox(height: 8),
            Text(
              _status!,
              style: TextStyle(
                color: _statusIsError ? mediumColor : lowColor,
                fontSize: 10,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            _configured ? 'Status: enabled · Model: ${_modelController.text}' : 'Status: not connected · Offline suggestions remain available',
            style: const TextStyle(color: muted, fontSize: 10),
          ),
          const SizedBox(height: 4),
          const Text(
            'Your key is encrypted with Android Keystore while stored. Direct mobile API calls are intended for personal testing; a public app should use a protected backend.',
            style: TextStyle(color: muted, fontSize: 9, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class PrivacyInfoCard extends StatelessWidget {
  const PrivacyInfoCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: panelLight,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Colors.white10),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: violet, size: 22),
          SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'You stay in control',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 4),
                Text(
                  'Notification history stays in app-private SQLite storage on this device, but the database is not encrypted in this build. Cloud AI is off by default; only selected, best-effort-redacted notification text is sent to your chosen provider. Notification access can expose message previews and other alert content.',
                  style: TextStyle(color: muted, fontSize: 10, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  final String title;
  final String action;
  final VoidCallback? onAction;

  const SectionHeading({
    super.key,
    required this.title,
    this.action = '',
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
        if (onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              minimumSize: const Size(42, 30),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              action,
              style: const TextStyle(
                color: violet,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 22),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Icon(icon, color: violet, size: 28),
          const SizedBox(height: 9),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted, fontSize: 11, height: 1.45),
          ),
        ],
      ),
    );
  }
}
