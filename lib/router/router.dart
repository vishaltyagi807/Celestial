import 'package:celestial/pages/home/home.page.dart';
import 'package:celestial/router/routes.dart';
import 'package:go_router/go_router.dart';

class CelestialRouter {
  CelestialRouter._();

  static final GoRouter router = GoRouter(
    initialLocation: CelestialRoutes.HOME_PAGE,
    routes: [
      GoRoute(
        path: CelestialRoutes.HOME_PAGE,
        builder: (context, state) => HomePage(),
      ),
    ],
  );
}
