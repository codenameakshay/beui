// Micro interactions catalog, in https://beui.dev/micro-interactions order.
import '../demos/feedback/lock_toggle_demo.dart';
import '../demos/feedback/message_status_demo.dart';
import '../demos/feedback/mute_toggle_demo.dart';
import '../demos/feedback/notification_bell_demo.dart';
import '../demos/feedback/poll_vote_demo.dart';
import '../demos/feedback/refresh_button_demo.dart';
import '../demos/feedback/send_button_demo.dart';
import '../demos/feedback/share_button_demo.dart';
import '../demos/feedback/status_icon_demo.dart';
import '../demos/micro/add_to_cart_demo.dart';
import '../demos/micro/bookmark_button_demo.dart';
import '../demos/micro/copy_button_demo.dart';
import '../demos/micro/delete_button_demo.dart';
import '../demos/micro/download_button_demo.dart';
import '../demos/micro/follow_button_demo.dart';
import '../demos/micro/like_button_demo.dart';
import '../demos/micro/star_rating_demo.dart';
import '../demos/micro/upvote_button_demo.dart';
import 'catalog.dart';

/// Micro interactions explorer entries.
const List<ExploreEntry> kMicroInteractions = [
  ExploreEntry(
    title: 'Like Button',
    slug: 'like-button',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A heart toggle that pops, throws a ring of sparks and rolls its count up when liked, and drains back quietly when unliked.',
    builder: likeButtonDemo,
    sourceFile: 'example/lib/demos/micro/like_button_demo.dart',
  ),
  ExploreEntry(
    title: 'Bookmark Button',
    slug: 'bookmark-button',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A save toggle that drops a filled ribbon into the bookmark from above, cuts a check into it and morphs the label to Saved.',
    builder: bookmarkButtonDemo,
    sourceFile: 'example/lib/demos/micro/bookmark_button_demo.dart',
  ),
  ExploreEntry(
    title: 'Upvote Button',
    slug: 'upvote-button',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A vote toggle that fills with colour from the bottom as the arrow shoots out the top, a +1 floats away and the count rolls up.',
    builder: upvoteButtonDemo,
    sourceFile: 'example/lib/demos/micro/upvote_button_demo.dart',
  ),
  ExploreEntry(
    title: 'Copy Button',
    slug: 'copy-button',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'Copies text and confirms it: the pill tints, the icon blurs into a check that draws its stroke, and Copy morphs letter by letter into Copied.',
    builder: copyButtonDemo,
    sourceFile: 'example/lib/demos/micro/copy_button_demo.dart',
  ),
  ExploreEntry(
    title: 'Follow Button',
    slug: 'follow-button',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'Follow in three beats: the pill closes into a circle with a spinner, a check draws itself in, then it opens into Following.',
    builder: followButtonDemo,
    sourceFile: 'example/lib/demos/micro/follow_button_demo.dart',
  ),
  ExploreEntry(
    title: 'Star Rating',
    slug: 'star-rating',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A star rating where a new score waves down the row: stars hop and fill in turn, the chosen one pops with sparks, and lowering it drains back.',
    builder: starRatingDemo,
    sourceFile: 'example/lib/demos/micro/star_rating_demo.dart',
  ),
  ExploreEntry(
    title: 'Add to Cart',
    slug: 'add-to-cart',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'An add to cart button that morphs into a quantity stepper: the pill resizes, minus and plus open out from the centre, and the count rolls.',
    builder: addToCartDemo,
    sourceFile: 'example/lib/demos/micro/add_to_cart_demo.dart',
  ),
  ExploreEntry(
    title: 'Delete Button',
    slug: 'delete-button',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A bin button that opens into a cross and a tick to confirm, then a spinner while it deletes, then a drawn check with Deleted.',
    builder: deleteButtonDemo,
    sourceFile: 'example/lib/demos/micro/delete_button_demo.dart',
  ),
  ExploreEntry(
    title: 'Download Button',
    slug: 'download-button',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A download where the whole button is the progress bar: colour sweeps across with drifting stripes, the label turns white as the fill passes, then it folds into a round check badge.',
    builder: downloadButtonDemo,
    sourceFile: 'example/lib/demos/micro/download_button_demo.dart',
  ),
  ExploreEntry(
    title: 'Send Button',
    slug: 'send-button',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A send you can watch go: the paper plane winds up and takes off with a contrail, dots bounce while it sends, a check pops in, and the plane loops back.',
    builder: sendButtonDemo,
    sourceFile: 'example/lib/demos/feedback/send_button_demo.dart',
  ),
  ExploreEntry(
    title: 'Refresh Button',
    slug: 'refresh-button',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'Arrows that wind back, spin up into a breathing spinner arc, then coast to land upright and hand over to a check as Refresh morphs to Updated.',
    builder: refreshButtonDemo,
    sourceFile: 'example/lib/demos/feedback/refresh_button_demo.dart',
  ),
  ExploreEntry(
    title: 'Message Status',
    slug: 'message-status',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'Delivery badges for chat: a progress ring closes into a check badge, a second badge slides out from behind it, and both fill blue when read.',
    builder: messageStatusDemo,
    sourceFile: 'example/lib/demos/feedback/message_status_demo.dart',
  ),
  ExploreEntry(
    title: 'Notification Bell',
    slug: 'notification-bell',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A bell that swings from its top with ring waves and a lagging clapper; the badge pops from its shoulder, bumps on each new count, and tucks back in when read.',
    builder: notificationBellDemo,
    sourceFile: 'example/lib/demos/feedback/notification_bell_demo.dart',
  ),
  ExploreEntry(
    title: 'Share Button',
    slug: 'share-button',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A round share button that fans its actions out on an arc, names each on hover, and turns the chosen one into a check. You decide what each action does.',
    builder: shareButtonDemo,
    sourceFile: 'example/lib/demos/feedback/share_button_demo.dart',
  ),
  ExploreEntry(
    title: 'Mute Toggle',
    slug: 'mute-toggle',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A speaker that recoils as its waves fold back in and a slash cuts through it, then pumps the waves back out with a ripple on unmute.',
    builder: muteToggleDemo,
    sourceFile: 'example/lib/demos/feedback/mute_toggle_demo.dart',
  ),
  ExploreEntry(
    title: 'Lock Toggle',
    slug: 'lock-toggle',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A padlock whose shackle drops home with a knock as the body fills solid and the key turns, then pops up and swings open on unlock.',
    builder: lockToggleDemo,
    sourceFile: 'example/lib/demos/feedback/lock_toggle_demo.dart',
  ),
  ExploreEntry(
    title: 'Poll Vote',
    slug: 'poll-vote',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'A one-tap poll: your ring fills with a check, your bar leads a wave of bars to their shares, and the percentages and vote total count up.',
    builder: pollVoteDemo,
    sourceFile: 'example/lib/demos/feedback/poll_vote_demo.dart',
  ),
  ExploreEntry(
    title: 'Status Icon',
    slug: 'status-icon',
    section: ExploreSection.microInteractions,
    isNew: true,
    blurb:
        'One status icon that morphs instead of swapping: a breathing arc spins while syncing, then sweeps on to close the ring, which fills green, amber or red as a white check, exclamation or cross draws in.',
    builder: statusIconDemo,
    sourceFile: 'example/lib/demos/feedback/status_icon_demo.dart',
  ),
];
