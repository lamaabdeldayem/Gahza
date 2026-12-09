import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../providers/session_provider.dart';
import '../../../models/artist.dart';
import '../data/portfolio_repository.dart';

PortfolioRepository? portfolioRepository(BuildContext context) {
  final uid = context.read<SessionProvider>().uid;
  return uid == null ? null : PortfolioRepository(artistId: uid);
}

StreamProvider<List<PortfolioItem>> portfolioStreamProvider({
  required PortfolioRepository repository,
  Widget? child,
}) => StreamProvider<List<PortfolioItem>>(
  create: (_) => repository.watchItems(),
  initialData: const [],
  child: child,
);
