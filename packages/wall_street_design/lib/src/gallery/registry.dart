import '../foundation/gallery.dart';
import '../components/action/action_gallery.dart';
import '../components/input_controls/input_controls_gallery.dart';
import '../components/pickers_commerce/pickers_commerce_gallery.dart';
import '../components/data_display/data_display_gallery.dart';
import '../components/media/ws_image.dart';
import '../components/media/ws_carousel.dart';
import '../components/media/ws_lightbox.dart';
import '../components/feedback/feedback_gallery.dart';
import '../components/feedback/ws_refresh.dart';
import '../components/surfaces_nav/surfaces_nav_gallery.dart';
import '../components/data_tracking/data_tracking_gallery.dart';
import '../motion/motion_gallery.dart';

/// Every component's gallery entries, section by section.
List<WsGalleryEntry> get wsGallery => <WsGalleryEntry>[
      ...actionGallery,
      ...inputControlsGallery,
      ...pickersCommerceGallery,
      ...dataDisplayGallery,
      ...imageGallery,
      ...carouselGallery,
      ...lightboxGallery,
      ...feedbackGallery,
      ...refreshGallery,
      ...surfacesNavGallery,
      ...dataTrackingGallery,
      ...motionGallery,
    ];
