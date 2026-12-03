import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

/// Landing page at `/` (outside the `/api` context path).
///
/// Returns a [PageView] so Jetleaf renders the JTL template through the
/// standard page pipeline instead of the JSON REST pipeline.
@Controller('/', true)
@Produces([MediaType.TEXT_HTML])
final class HomeController {
  @GetMapping(produces: [MediaType.TEXT_HTML])
  PageView index() {
    return PageView('index')
      ..addAttribute('title', 'Jetleaf Builder')
      ..addAttribute('headline', 'Scaffold Jetleaf projects with confidence')
      ..addAttribute(
        'subtitle',
        'Generate typed, AOT-ready projects with the packages you need — web, data, retry, scheduling, validation and more.',
      )
      ..addAttribute('version', JetleafVersion.getVersion())
      ..addAttribute('endpoints', [
        {'path': '/api/health', 'label': 'Health'},
        {'path': '/api/packages', 'label': 'Package marketplace'},
        {'path': '/api/metric', 'label': 'Generation statistics'},
        {'path': '/api/monitor', 'label': 'Performance'},
      ]);
  }
}
