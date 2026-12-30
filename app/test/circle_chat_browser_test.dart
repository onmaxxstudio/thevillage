@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:ask_the_village/screens/circle_screen.dart';
import 'package:ask_the_village/widgets/home_typography.dart';
import 'package:ask_the_village/services/circle_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_firestore_web/cloud_firestore_web.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_web/firebase_auth_web.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_web/firebase_core_web.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:shared_preferences_web/shared_preferences_web.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web/web.dart' as web;

Future<void> loadSdk() async {
  final ready = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = 'http://127.0.0.1:8765/avatar-firebase-sdk.js';
  script.addEventListener('load', ((web.Event _) => ready.complete()).toJS);
  script.addEventListener(
    'error',
    ((web.Event _) => ready.completeError(
      StateError('Test SDK did not load'),
    )).toJS,
  );
  web.document.head!.appendChild(script);
  await ready.future.timeout(const Duration(seconds: 20));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Circle chat works between members at phone, tablet and desktop sizes',
    (tester) async {
      final previousErrorHandler = FlutterError.onError;
      FlutterError.onError = (details) {
        FlutterError.dumpErrorToConsole(details, forceReport: true);
        previousErrorHandler?.call(details);
      };
      addTearDown(() => FlutterError.onError = previousErrorHandler);
      const options = FirebaseOptions(
        apiKey: 'emulator-key',
        appId: '1:123:web:chat',
        messagingSenderId: '123',
        projectId: 'demo-village',
      );
      const password = 'local-emulator-test-password';
      await tester.runAsync(() async {
        globalContext['flutterfire_web_sdk_version'] = '12.19.0'.toJS;
        await loadSdk();
        FirebaseCoreWeb.registerWith(webPluginRegistrar);
        FirebaseAuthWeb.registerWith(webPluginRegistrar);
        FirebaseFirestoreWeb.registerWith(webPluginRegistrar);
        SharedPreferencesPlugin.registerWith(webPluginRegistrar);
        await Firebase.initializeApp(options: options);
      });
      final auth = FirebaseAuth.instance;
      final db = FirebaseFirestore.instance;
      final service = CircleService();
      late String aliceUid;
      late String bobUid;
      late FirebaseFirestore peerDb;
      await tester.runAsync(() async {
        await auth.useAuthEmulator('127.0.0.1', 9099);
        db.useFirestoreEmulator('127.0.0.1', 8080);
        final alice = await auth.createUserWithEmailAndPassword(
          email: 'circle-alice@example.test',
          password: password,
        );
        aliceUid = alice.user!.uid;
        await alice.user!.updateDisplayName('ChatAlice');
        await auth.signOut();
        final bob = await auth.createUserWithEmailAndPassword(
          email: 'circle-bob@example.test',
          password: password,
        );
        bobUid = bob.user!.uid;
        await bob.user!.updateDisplayName('ChatBob');
        await service.sendRequest(
          CirclePerson(uid: aliceUid, username: 'ChatAlice'),
        );
        await auth.signOut();
        await auth.signInWithEmailAndPassword(
          email: 'circle-alice@example.test',
          password: password,
        );
        await service.acceptRequest(
          CircleRequest(
            sender: CirclePerson(uid: bobUid, username: 'ChatBob'),
            createdAt: DateTime.now(),
          ),
        );
        final peer = await Firebase.initializeApp(
          name: 'chat-peer',
          options: options,
        );
        final peerAuth = FirebaseAuth.instanceFor(app: peer);
        peerDb = FirebaseFirestore.instanceFor(app: peer);
        await peerAuth.useAuthEmulator('127.0.0.1', 9099);
        peerDb.useFirestoreEmulator('127.0.0.1', 8080);
        await peerAuth.signInWithEmailAndPassword(
          email: 'circle-bob@example.test',
          password: password,
        );
        // Existing histories larger than the former 100-message limit remain visible.
        final batch = db.batch();
        for (var i = 0; i < 105; i++) {
          batch.set(
            db
                .collection('conversations')
                .doc(service.conversationId(bobUid))
                .collection('messages')
                .doc('history-$i'),
            {
              'senderUid': aliceUid,
              'recipientUid': bobUid,
              'text': 'History $i',
              'createdAt': FieldValue.serverTimestamp(),
              'readAt': null,
            },
          );
        }
        await batch.commit();
        expect((await service.messages(bobUid).first).length, 105);
        await db.collection('circles').doc(aliceUid).collection('activity').add({
          'authorUid': aliceUid, 'authorName': 'ChatAlice', 'kind': 'win',
          'text': 'My private circle win', 'groupId': '',
          'createdAt': FieldValue.serverTimestamp(),
        });
        await peerDb.collection('circles').doc(bobUid).collection('settings').doc('profile').set({
          'statusText': '[circle-need]Encouragement\nDoing better this week',
          'statusUpdatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });

      const legacyKey = r'ask_the_village_circle_messages_$uid';
      const legacyCache = [
        '{"memberName":"@OtherMember","text":"Unassigned legacy history","createdAt":"2026-01-01T00:00:00Z"}',
      ];
      await tester.runAsync(
        () => SharedPreferencesAsync().setStringList(legacyKey, legacyCache),
      );

      Future<void> visible(Finder finder) async {
        for (var i = 0; i < 160 && finder.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
        }
        expect(finder, findsWidgets);
        await tester.ensureVisible(finder.first);
        await tester.pump(const Duration(milliseconds: 400));
      }

      Future<void> tapText(String value) async {
        debugPrint('Chat test action: $value');
        final finder = find.text(value);
        await visible(finder);
        for (
          var i = 0;
          i < 160 && finder.hitTestable().evaluate().isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
        }
        expect(finder.hitTestable(), findsWidgets);
        await tester.tap(finder.hitTestable().first);
        await tester.pump(const Duration(milliseconds: 400));
      }

      Future<void> dismiss() async {
        await tester.pageBack();
        await tester.pump(const Duration(milliseconds: 400));
      }

      Future<void> peerSend(String text) async {
        await tester.runAsync(() async {
          final conversation = peerDb
              .collection('conversations')
              .doc(service.conversationId(bobUid));
          final batch = peerDb.batch();
          batch.set(conversation, {
            'members': [aliceUid, bobUid]..sort(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          batch.set(conversation.collection('messages').doc(), {
            'senderUid': bobUid,
            'recipientUid': aliceUid,
            'text': text,
            'createdAt': FieldValue.serverTimestamp(),
            'readAt': null,
          });
          await batch.commit();
        });
      }

      // An unread message arriving after the displayed snapshot must not
      // be acknowledged by a delayed read receipt for the older snapshot.
      await peerSend('Read receipt snapshot');
      late List<CircleMessage> displayed;
      await tester.runAsync(() async {
        displayed = await service.messages(bobUid)
            .firstWhere((items) => items.any((m) => m.text == 'Read receipt snapshot'))
            .timeout(const Duration(seconds: 10));
      });
      await peerSend('Arrived after snapshot');
      await tester.runAsync(() async {
        await service.markDisplayedMessagesRead(bobUid, displayed);
        final current = await service.messages(bobUid)
            .firstWhere((items) => items.any((m) => m.text == 'Arrived after snapshot'))
            .timeout(const Duration(seconds: 10));
        expect(current.singleWhere((m) => m.text == 'Arrived after snapshot').readAt, isNull);
        await service.markMessagesRead(bobUid);
      });

      for (final size in [
        const Size(390, 844),
        const Size(768, 1024),
        const Size(1440, 1000),
      ]) {
        debugPrint('Chat test viewport: $size');
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(const MaterialApp(home: CircleScreen()));
        await tester.pump(const Duration(milliseconds: 400));
        await visible(find.text('Circle Pulse'));
        await visible(find.text('I Need Support'));
        await visible(find.text('Do Life Together'));
        await visible(find.text('Circle Activity'));
        await visible(find.text('Check In'));
        await visible(find.text('Add or remove people'));
        await visible(find.text('My private circle win'));
        await visible(find.text('Doing better this week'));
        await visible(find.text('Your Circle Today'));
        await visible(find.text('1 person checked in'));
        await visible(find.text('1 could use some love'));
        expect(find.byKey(ValueKey('circle-today-$bobUid')), findsOneWidget);
        expect(find.text('My People (1)'), findsNothing);
        await visible(find.text('Send Love'));
        await visible(find.text('Message'));
        await visible(find.text('Manage Circle'));
        final summaryRect = tester.getRect(find.byKey(const ValueKey('circle-today-summary')));
        final actionRect = tester.getRect(find.byKey(const ValueKey('circle-quick-actions')));
        final pulseRect = tester.getRect(find.byKey(const ValueKey('circle-pulse')));
        final manageRect = tester.getRect(find.byKey(const ValueKey('circle-management-actions')));
        expect(summaryRect.bottom, lessThanOrEqualTo(actionRect.top));
        expect(actionRect.bottom, lessThanOrEqualTo(pulseRect.top));
        expect(pulseRect.bottom, lessThanOrEqualTo(manageRect.top));
        expect(tester.getCenter(find.text('Send Love')).dx,
          lessThan(tester.getCenter(find.text('Message')).dx));
        expect(tester.getCenter(find.text('Message')).dx,
          lessThan(tester.getCenter(find.text('I Need Support')).dx));
        expect(tester.getCenter(find.text('Do Life Together')).dx,
          lessThan(tester.getCenter(find.text('Manage Circle')).dx));
        // Compare the actual native Circle text with the Home dashboard's
        // rendered type, not merely the unscaled source font sizes.
        final circleContext = tester.element(find.byType(CircleScreen));
        final metrics = HomeOverviewTypography.of(circleContext);
        final contentWidth = metrics.canvasWidth - 36;
        final reference = HomeCardTypography(circleContext,
            contentWidth < 320 ? contentWidth : (contentWidth - 12) / 2);
        for (final label in ['Your Circle Today', 'Send Love', 'Message',
          'I Need Support', 'Circle Pulse', 'Do Life Together', 'Manage Circle',
          'Circle Activity']) {
          final style = tester.widget<Text>(find.text(label)).style!;
          expect(style.fontSize, closeTo(reference.title.fontSize! * metrics.visibleFactor, .01));
          expect(style.fontWeight, reference.title.fontWeight);
        }
        for (final label in ['Your people. Your space. Your support.',
          '1 person checked in', '1 could use some love',
          'Quickly check in and share how you’re doing with your circle.',
          'Plan, share & support', 'Add or remove people', 'See all']) {
          final style = tester.widget<Text>(find.text(label)).style!;
          expect(style.fontSize, closeTo(reference.subtitle.fontSize! * metrics.visibleFactor, .01));
          expect(style.fontWeight, reference.subtitle.fontWeight);
        }

        expect(tester.takeException(), isNull);
        expect(find.text('From your people'), findsNothing);
        await tapText('Manage Circle');
        await visible(find.text('My connections'));
        await dismiss();
        await tapText('I Need Support');
        await visible(find.text('What do you need?'));
        await dismiss();
        await tapText('Send Love');
        await visible(find.text('@ChatBob'));
        await dismiss();
        await tapText('Do Life Together');
        await visible(find.text('Find a Journey Partner'));
        expect(find.byType(BottomSheet), findsNothing);
        await tester.pageBack();
        await tester.pump(const Duration(milliseconds: 400));
        await tapText('Message');
        expect(find.byType(BottomSheet), findsNothing);
        await tapText('Circle chats');
        await peerSend('Unread ${size.width}');
        await visible(find.byIcon(Icons.mark_chat_unread_rounded));
        await tapText('@ChatBob');
        await visible(find.text('Messages between you'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pump();
        await tester.scrollUntilVisible(
          find.text('History 104'),
          240,
          scrollable: find.byType(Scrollable).last,
          maxScrolls: 100,
        );
        await tester.scrollUntilVisible(
          find.text('Message'),
          -240,
          scrollable: find.byType(Scrollable).last,
          maxScrolls: 100,
        );
        await tapText('Message');
        await tapText('Send Private Message');
        await visible(find.text('Write a message first.'));
        final sent = 'UI message ${size.width}';
        await tester.enterText(find.byType(TextField).last, sent);
        await tapText('Send Private Message');
        // Give the SDK time to acknowledge the write before selecting the member again.
        await tester.runAsync(() async {
          await service
              .messages(bobUid)
              .firstWhere((items) => items.any((m) => m.text == sent))
              .timeout(const Duration(seconds: 10));
        });
        for (
          var i = 0;
          i < 160 && find.text('Message @ChatBob').evaluate().isNotEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
        }
        expect(find.text('Message @ChatBob'), findsNothing);
        await tester.pump(const Duration(milliseconds: 500));
        await tapText('@ChatBob');
        await visible(find.text(sent));
        final reply = 'Live reply ${size.width}';
        await peerSend(reply);
        await visible(find.text(reply));
        await dismiss();
        await tapText('@ChatBob');
        await tapText('Send Love');
        await tapText('Thinking of you');
        await tester.runAsync(() async {
          await service
              .messages(bobUid)
              .firstWhere(
                (items) => items.any((m) => m.text == 'Thinking of you'),
              )
              .timeout(const Duration(seconds: 10));
        });
        await tester.pump(const Duration(milliseconds: 400));
        await tapText('@ChatBob');
        await tapText('Remove from Circle');
        await tapText('Cancel');
        await tester.pageBack();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      await tester.runAsync(() async {
        final cache = SharedPreferencesAsync();
        final aliceCache = await cache.getStringList(
          'ask_the_village_circle_messages_$aliceUid',
        );
        expect(aliceCache, isNotNull);
        expect(
          aliceCache!.where((item) => item.contains('UI message ')).length,
          3,
        );
        expect(
          await cache.getStringList('ask_the_village_circle_messages_$bobUid'),
          isNull,
        );
        expect(await cache.getStringList(legacyKey), legacyCache);
        await auth.signOut();
        await auth.signInWithEmailAndPassword(
          email: 'circle-alice@example.test',
          password: password,
        );
        final history = await service.messages(bobUid).first;
        expect(
          history.where((m) => m.text.startsWith('UI message ')).length,
          3,
        );
        expect(
          history.where((m) => m.text.startsWith('Live reply ')).length,
          3,
        );
        expect(history.where((m) => m.text.startsWith('History ')).length, 105);
        await service.markMessagesRead(bobUid);
        // Read the authoritative server snapshot after the write. The first
        // stream emission immediately after re-auth can be a stale SDK cache.
        final unreadOnServer = await db.collection('conversations')
            .doc(service.conversationId(bobUid)).collection('messages')
            .where('recipientUid', isEqualTo: aliceUid)
            .where('readAt', isNull: true)
            .get(const GetOptions(source: Source.server));
        expect(unreadOnServer.docs, isEmpty);
      });
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
