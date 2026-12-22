// Micro interactions catalog, in https://beui.dev/micro-interactions order.
import '../demos/micro/like_button_demo.dart';
import '../demos/micro/bookmark_button_demo.dart';
import '../demos/micro/upvote_button_demo.dart';
import '../demos/micro/copy_button_demo.dart';
import '../demos/micro/follow_button_demo.dart';
import '../demos/micro/star_rating_demo.dart';
import '../demos/micro/add_to_cart_demo.dart';
import '../demos/micro/delete_button_demo.dart';
import '../demos/micro/download_button_demo.dart';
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
];
