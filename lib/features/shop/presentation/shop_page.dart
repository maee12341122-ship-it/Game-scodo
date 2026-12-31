import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/bootstrap/app_bootstrap.dart';

class ShopPage extends StatefulWidget {
  const ShopPage({super.key});
  @override
  State<ShopPage> createState() => _ShopPageState();
}

class _ShopPageState extends State<ShopPage> {
  bool loading = true;
  bool busy = false;
  String? message;
  int balance = 0;
  List<Map<String, dynamic>> items = [];
  Set<String> owned = <String>{};
  Set<String> equipped = <String>{};
  String? activeCompanionId;

  bool get signedIn => AppBootstrap.isSupabaseInitialized &&
      Supabase.instance.client.auth.currentUser != null;

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load() async {
    if (mounted) setState(() { loading = true; message = null; });
    if (!signedIn) {
      if (mounted) setState(() { loading = false; message = 'المتجر السحابي يحتاج إلى تسجيل الدخول. يمكنك اللعب كضيف دون مشتريات.'; });
      return;
    }
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser!.id;
      final result = await Future.wait<dynamic>([
        client.from('shop_catalog').select().eq('is_active', true).order('coin_price'),
        client.from('player_inventory').select().eq('user_id', uid),
        client.from('player_wallets').select().eq('user_id', uid).maybeSingle(),
        client.from('companion_customizations').select().eq('user_id', uid).maybeSingle(),
      ]);
      if (!mounted) return;
      final custom = result[3] as Map?;
      final currentCosmetics = custom?['equipped_cosmetics'];
      setState(() {
        items = (result[0] as List).map((r) => Map<String, dynamic>.from(r as Map)).toList();
        owned = (result[1] as List).map((r) => (r as Map)['item_id'].toString()).toSet();
        balance = ((result[2] as Map?)?['available_balance'] as num?)?.toInt() ?? 0;
        equipped = currentCosmetics is List ? currentCosmetics.map((v) => v.toString()).toSet() : <String>{};
        activeCompanionId = custom?['active_companion_id']?.toString();
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { loading = false; message = 'تعذر تحميل المتجر. تحقق من الاتصال.'; });
    }
  }

  IconData iconFor(String category) => switch (category) {
    'companion' => Icons.pets_outlined,
    'hat' => Icons.checkroom_outlined,
    'glasses' => Icons.visibility_outlined,
    'outfit' => Icons.accessibility_new,
    'background' => Icons.wallpaper_outlined,
    'effect' => Icons.auto_awesome_outlined,
    'animation' => Icons.animation,
    _ => Icons.auto_awesome,
  };

  String titleOf(Map<String, dynamic> item) =>
      item['title_ar']?.toString() ?? item['title_en']?.toString() ?? 'عنصر';

  Future<void> purchase(Map<String, dynamic> item) async {
    if (!signedIn || busy) return;
    final itemId = item['item_id'].toString();
    setState(() { busy = true; message = null; });
    try {
      final result = await Supabase.instance.client.rpc<dynamic>(
        'purchase_cosmetic',
        params: <String, Object?>{
          'p_item_id': itemId,
          'p_idempotency_key': const Uuid().v4(),
        },
      );
      if (result is Map && result['success'] != true) {
        throw StateError('Purchase was not accepted.');
      }
      if (item['category'] == 'companion') {
        final companionId = itemId.replaceAll('_companion', '');
        await Supabase.instance.client.rpc<dynamic>(
          'equip_companion',
          params: <String, Object?>{'p_companion_id': companionId},
        );
      } else {
        await Supabase.instance.client.rpc<dynamic>(
          'equip_cosmetic',
          params: <String, Object?>{'p_item_id': itemId},
        );
      }
      await load();
      if (mounted) setState(() => message = 'تم الشراء وتجهيز العنصر.');
    } catch (_) {
      if (mounted) {
        setState(() => message = 'لم يكتمل الشراء. تحقق من الرصيد أو ملكية العنصر.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> equip(Map<String, dynamic> item) async {
    if (!signedIn || busy) return;
    final itemId = item['item_id'].toString();
    setState(() { busy = true; message = null; });
    try {
      if (item['category'] == 'companion') {
        await Supabase.instance.client.rpc<dynamic>(
          'equip_companion',
          params: <String, Object?>{
            'p_companion_id': itemId.replaceAll('_companion', ''),
          },
        );
      } else {
        await Supabase.instance.client.rpc<dynamic>(
          'equip_cosmetic',
          params: <String, Object?>{'p_item_id': itemId},
        );
      }
      await load();
      if (mounted) setState(() => message = 'تم تجهيز العنصر.');
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر تجهيز العنصر.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget itemCard(Map<String, dynamic> item) {
    final id = item['item_id'].toString();
    final isOwned = owned.contains(id);
    final isEquipped = item['category'] == 'companion'
        ? activeCompanionId == id.replaceAll('_companion', '')
        : equipped.contains(id);
    final category = item['category']?.toString() ?? '';
    final description = item['description_ar']?.toString() ?? '';
    final price = (item['coin_price'] as num?)?.toInt() ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 25,
              child: Icon(iconFor(category)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titleOf(item), style: Theme.of(context).textTheme.titleMedium),
                  if (description.isNotEmpty) Text(description, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 4),
                  Text(
                    'السعر: ' + price.toString() + ' عملة · ' + (item['rarity']?.toString() ?? ''),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (isOwned && isEquipped)
              const Chip(label: Text('مجهز'))
            else if (isOwned)
              FilledButton.tonal(
                onPressed: busy ? null : () => equip(item),
                child: const Text('تجهيز'),
              )
            else
              FilledButton(
                onPressed: busy || balance < price ? null : () => purchase(item),
                child: const Text('شراء'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('المتجر'),
      actions: [
        IconButton(onPressed: loading ? null : load, icon: const Icon(Icons.refresh)),
      ],
    ),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Icon(Icons.account_balance_wallet_outlined),
                        const SizedBox(width: 10),
                        const Expanded(child: Text('رصيدك الحالي')),
                        Text(balance.toString() + ' عملة',
                            style: Theme.of(context).textTheme.titleLarge),
                      ],
                    ),
                  ),
                ),
                if (message != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(message!, textAlign: TextAlign.center),
                  ),
                if (!signedIn)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(children: [
                        Text(message ?? 'سجّل الدخول لشراء العناصر وحفظ ملكيتها.'),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: () => context.go('/account'),
                          child: const Text('تسجيل الدخول'),
                        ),
                      ]),
                    ),
                  )
                else if (items.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('لا توجد عناصر متاحة حالياً.'),
                    ),
                  )
                else
                  ...items.map(itemCard),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => context.go('/player'),
                  child: const Text('العودة إلى ملف اللاعب'),
                ),
              ],
            ),
          ),
  );
}
