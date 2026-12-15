import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class FavoritesTab extends StatelessWidget {
  const FavoritesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final products = [for (final id in s.favs) if (s.byId[id] != null) s.byId[id]!];
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
          child: Row(children: [
            Expanded(child: T('Дӯстдоштаҳо', style: serifStyle(32))),
            if (products.isNotEmpty)
              Text('${products.length} ${tr('дона')}', style: const TextStyle(color: C.sub)),
          ]),
        ),
      ),
      if (products.isEmpty)
        SliverToBoxAdapter(
          child: EmptyState(Icons.favorite_border_rounded, 'Ҳоло холӣ аст',
              'Либосҳои писандидаро бо ♡ қайд кунед — онҳо дар ин ҷо нигоҳ дошта мешаванд.',
              action: 'Ба каталог', onAction: () => s.openCategory('all')),
        )
      else
        ProductGrid(products),
      const SliverToBoxAdapter(child: SizedBox(height: 120)),
    ]);
  }
}
