import 'package:flutter/material.dart';

import 'consensus_traceability_screen.dart';
import 'memo_screen.dart';
import 'message_screen.dart';

class StudioHomeShell extends StatefulWidget {
  const StudioHomeShell({
    super.key,
    this.messageScreen,
    this.memoScreen,
    this.consensusScreen,
  });

  final Widget? messageScreen;
  final Widget? memoScreen;
  final Widget? consensusScreen;

  @override
  State<StudioHomeShell> createState() => _StudioHomeShellState();
}

class _StudioHomeShellState extends State<StudioHomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final page = switch (_index) {
      0 => widget.messageScreen ?? const MessageScreen(),
      1 => widget.memoScreen ?? const MemoScreen(),
      _ => widget.consensusScreen ?? const ConsensusTraceabilityScreen(),
    };
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              labelType: NavigationRailLabelType.all,
              onDestinationSelected: (index) => setState(() => _index = index),
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.chat_bubble_outline),
                  selectedIcon: Icon(Icons.chat_bubble),
                  label: Text('消息'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.sticky_note_2_outlined),
                  selectedIcon: Icon(Icons.sticky_note_2),
                  label: Text('备忘'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.account_tree_outlined),
                  selectedIcon: Icon(Icons.account_tree),
                  label: Text('共识'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: page),
          ],
        ),
      ),
    );
  }
}
