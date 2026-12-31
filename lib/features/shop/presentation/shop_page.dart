import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../../../core/database/app_database.dart';
import '../../sync/sync_manager.dart';
import '../data/local_purchase_queue.dart';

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
  Set<String> pendingItems = <String>{};

  bool get signedIn => AppBootstrap.isSupabaseInitialized &&
      Supabase.instance.client.auth.currentUser != null;

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  String _cacheKey(String userId) => 'mind_orbit.shop.snapshot.$userId';

  Future<void> _saveCache(String userId, Map<String, Object?> snapshot) async {
    await AppBootstrap.database.into(AppBootstrap.database.localUserSettings)
        .insertOnConflictUpdate(
      LocalUserSettingsCompanion.insert(
        settingKey: _cacheKey(userId),
        settingValue: jsonEncode(snapshot),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<Map<String, dynamic>?> _readCache(String userId) async {
    final row = await (AppBootstrap.database.select(
      AppBootstrap.database.localUserSettings,
    )..where((setting) => setting.settingKey.equals(_cacheKey(userId))))
        .getSingleOrNull();
    if (row == null) return null;
    final decoded = jsonDecode(row.settingValue);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        loading = true;
        message = null;
      });
    }
    if (!signedIn) {
      if (mounted) {
        setState(() {
          loading = false;
          message =
              'المتجر السحابي يحتاج إلى تسجيل الدخول. يمكنك اللعب كضيف دون مشتريات.';
        });
      }
      return;
    }

    final client = Supabase.instance.client;
    final uid = client.auth.currentUser!.id;
    try {
      final result = await Future.wait<dynamic>([
        client.from('shop_catalog').select().eq('is_active', true).order('coin_price'),
        client.from('player_inventory').select().eq('user_id', uid),
        client.from('player_wallets').select().eq('user_id', uid).maybeSingle(),
        client.from('companion_customizations').select().eq('user_id', uid).maybeSingle(),
      ]);

      final nextItems = (result[0] as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      final nextOwned = (result[1] as List)
          .map((row) => (row as Map)['item_id'].toString())
          .toSet();
      final nextBalance =
          ((result[2] as Map?)?['available_balance'] as num?)?.toInt() ?? 0;
      final custom = result[3] as Map?;
      final currentCosmetics = custom?['equipped_cosmetics'];
      final nextEquipped = currentCosmetics is List
          ? currentCosmetics.map((value) => value.toString()).toSet()
          : <String>{};
      final nextCompanion = custom?['active_companion_id']?.toString();

      try {
        await _saveCache(uid, <String, Object?>{
          'items': nextItems,
          'owned': nextOwned.toList(),
          'balance': nextBalance,
          'equipped': nextEquipped.toList(),
          'activeCompanionId': nextCompanion,
        });
      } catch (error) {
        debugPrint('MIND ORBIT shop cache update failed: $error');
      }

      final purchases = await LocalPurchaseQueue(AppBootstrap.database).forUser(uid);
      if (!mounted) return;
      setState(() {
        items = nextItems;
        owned = nextOwned;
        balance = nextBalance;
        equipped = nextEquipped;
        activeCompanionId = nextCompanion;
        pendingItems = purchases
            .where((purchase) => purchase.requestState == 'pending')
            .map((purchase) => purchase.itemId)
            .toSet();
        loading = false;
        message = purchases.any((purchase) => purchase.requestState == 'rejected')
            ? 'هناك طلب شراء رُفض عند التحقق من رصيد الحساب. راجع العنصر ثم أعد المحاولة.'
            : null;
      });
    } catch (_) {
      try {
        final cached = await _readCache(uid);
        final purchases = await LocalPurchaseQueue(AppBootstrap.database).forUser(uid);
        if (!mounted) return;
        if (cached == null) {
          setState(() {
            loading = false;
            message = 'المتجر غير متصل ولا توجد نسخة محفوظة سابقة.';
          });
          return;
        }
        setState(() {
          items = (cached['items'] as List? ?? <dynamic>[])
              .map((row) => Map<String, dynamic>.from(row as Map))
              .toList();
          owned = (cached['owned'] as List? ?? <dynamic>[])
              .map((value) => value.toString())
              .toSet();
          balance = (cached['balance'] as num?)?.toInt() ?? 0;
          equipped = (cached['equipped'] as List? ?? <dynamic>[])
              .map((value) => value.toString())
              .toSet();
          activeCompanionId = cached['activeCompanionId']?.toString();
          pendingItems = purchases
              .where((purchase) => purchase.requestState == 'pending')
              .map((purchase) => purchase.itemId)
              .toSet();
          loading = false;
          message =
              'أنت غير متصل. هذه آخر بيانات محفوظة، وطلبات الشراء الجديدة ستحتاج تحقق الخادم عند عودة الاتصال.';
        });
      } catch (_) {
        if (mounted) {
          setState(() {
            loading = false;
            message = 'تعذر تحميل المتجر أو النسخة المحفوظة.';
          });
        }
      }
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
    final category = item['category']?.toString() ?? '';
    final client = Supabase.instance.client;
    final queue = LocalPurchaseQueue(AppBootstrap.database);
    final currentUserId = client.auth.currentUser!.id;

    setState(() {
      busy = true;
      message = null;
    });

    final probe = InternetProbe();
    try {
      final online = await probe.isInternetReachable();
      if (!online) {
        final request = await queue.enqueue(
          userId: currentUserId,
          itemId: itemId,
          category: category,
        );
        if (mounted) {
          setState(() {
            pendingItems.add(itemId);
            message =
                'حُفظ طلب الشراء على الجهاز. لن تُمنح الملكية أو تُخصم العملات إلا بعد تحقق الخادم عند عودة الاتصال.';
          });
        }
        debugPrint(
          'MIND ORBIT queued offline purchase: ${request.purchaseRequestId}',
        );
        return;
      }

      // Persist the idempotency key before making the RPC and reserve its
      // outbox row so the background worker cannot race this foreground call.
      final request = await queue.enqueueImmediateIfNew(
        userId: currentUserId,
        itemId: itemId,
        category: category,
      );
      if (request == null) {
        if (mounted) {
          setState(() {
            pendingItems.add(itemId);
            message =
                'يوجد طلب شراء سابق قيد التحقق. سيُحدّث المخزون عند وصول تأكيد الخادم.';
          });
        }
        return;
      }

      Map<String, dynamic> receipt;
      try {
        final response = await client.rpc<dynamic>(
          'purchase_cosmetic',
          params: <String, Object?>{
            'p_item_id': itemId,
            'p_idempotency_key': request.purchaseRequestId,
          },
        );
        if (response is! Map || response['success'] != true) {
          final rejection = response is Map
              ? (response['error']?.toString() ?? 'purchase_rejected')
              : 'invalid_purchase_response';
          await queue.setStatus(
            requestId: request.purchaseRequestId,
            status: 'rejected',
            resultJson: jsonEncode(<String, Object?>{'error': rejection}),
          );
          await queue.setOutboxStatus(
            requestId: request.purchaseRequestId,
            status: 'rejected',
            error: rejection,
          );
          if (mounted) {
            setState(() => message =
                'لم يُقبل الشراء. تحقق من الرصيد أو ملكية العنصر.');
          }
          return;
        }
        receipt = Map<String, dynamic>.from(response);
      } on PostgrestException catch (error) {
        const permanentCodes = <String>{
          'P0001',
          'P0002',
          '22023',
          '42501',
          '23505',
          '22003',
        };
        if (error.code != null && permanentCodes.contains(error.code)) {
          await queue.setStatus(
            requestId: request.purchaseRequestId,
            status: 'rejected',
            resultJson: jsonEncode(<String, Object?>{
              'error': error.message,
              'code': error.code,
            }),
          );
          await queue.setOutboxStatus(
            requestId: request.purchaseRequestId,
            status: 'rejected',
            error: error.message,
          );
          if (mounted) {
            setState(() => message =
                'لم يُقبل الشراء: تحقق من الرصيد أو من توفر العنصر.');
          }
        } else {
          // The server may already have committed the purchase but the
          // response was lost. Requeue with the SAME idempotency key.
          await queue.setOutboxStatus(
            requestId: request.purchaseRequestId,
            status: 'pending',
            error: error.message,
          );
          if (mounted) {
            setState(() {
              pendingItems.add(itemId);
              message =
                  'لم يصل تأكيد الشراء. أُعيد الطلب إلى قائمة المزامنة بنفس رقم العملية لتجنب الخصم المكرر.';
            });
          }
        }
        return;
      } catch (error) {
        await queue.setOutboxStatus(
          requestId: request.purchaseRequestId,
          status: 'pending',
          error: error.toString(),
        );
        if (mounted) {
          setState(() {
            pendingItems.add(itemId);
            message =
                'انقطع الاتصال أثناء تأكيد الشراء. سيُعاد التحقق بنفس رقم العملية دون تكرار الخصم.';
          });
        }
        return;
      }

      // Mark the server debit/inventory write as final before trying to equip.
      await queue.setStatus(
        requestId: request.purchaseRequestId,
        status: 'confirmed',
        resultJson: jsonEncode(receipt),
      );
      await queue.setOutboxStatus(
        requestId: request.purchaseRequestId,
        status: 'synced',
      );
      await load();

      try {
        if (category == 'companion') {
          final companionId = itemId.replaceAll('_companion', '');
          await client.rpc<dynamic>(
            'equip_companion',
            params: <String, Object?>{'p_companion_id': companionId},
          );
        } else {
          await client.rpc<dynamic>(
            'equip_cosmetic',
            params: <String, Object?>{'p_item_id': itemId},
          );
        }
        await load();
        if (mounted) setState(() => message = 'تم الشراء وتجهيز العنصر.');
      } catch (equipError) {
        await load();
        if (mounted) {
          setState(() => message =
              'تم الشراء وحُفظت الملكية، لكن تعذر التجهيز الآن. استخدم زر «تجهيز» من المخزون.');
        }
        debugPrint(
          'MIND ORBIT item purchased but equipment failed: $equipError',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => message = 'تعذر إنشاء طلب الشراء. حاول مرة أخرى.');
      }
      debugPrint('MIND ORBIT purchase flow failed: $error');
    } finally {
      probe.close();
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
            else if (pendingItems.contains(id))
              const Chip(label: Text('بانتظار تحقق الخادم'))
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
