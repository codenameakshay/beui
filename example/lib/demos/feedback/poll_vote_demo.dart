// ignore: implementation_imports
import 'package:beui/src/motion/feedback/poll_vote.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiPollVote]. Pick an option to vote; pick another to
/// move your vote.
Widget pollVoteDemo(BuildContext context) => const _PollVoteDemo();

const _options = [
  BeuiPollOption(id: 'springs', label: 'Springs', votes: 42),
  BeuiPollOption(id: 'curves', label: 'Easing curves', votes: 27),
  BeuiPollOption(id: 'both', label: 'Both, it depends', votes: 31),
];

class _PollVoteDemo extends StatefulWidget {
  const _PollVoteDemo();

  @override
  State<_PollVoteDemo> createState() => _PollVoteDemoState();
}

class _PollVoteDemoState extends State<_PollVoteDemo> {
  String? _vote;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: BeuiPollVote(
        sound: true,
        options: _options,
        controlled: true,
        value: _vote,
        onValueChange: (id) => setState(() => _vote = id),
      ),
    );
  }
}
