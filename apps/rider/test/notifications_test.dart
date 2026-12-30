import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ride_rider/api.dart';
import 'package:ride_rider/controller.dart';
import 'package:ride_rider/main.dart';

Map<String,dynamic> item(String id, String title) => {
  'id': id,
  'title': title,
  'type': 'ride_accepted',
  'message': 'Driver update for your trip',
  'ride_id': 'ride-1',
  'read_at': null,
  'created_at': '2026-12-28T12:00:00Z',
};

void main() {
  http.Response response(dynamic value, [int status=200]) =>
      http.Response(jsonEncode(value),status,headers:{'content-type':'application/json'});

  test('durable inbox, pagination, unread filter and read actions', () async {
    final data=[item('n3','Ride accepted'),item('n2','Driver arrived'),item('n1','Ride requested')];
    int unread()=>data.where((n)=>n['read_at']==null).length;
    final requests=<String>[];
    final api=RiderApi(baseUrl:'https://example.test/api/v1',client:MockClient((req) async {
      final path=req.url.path.replaceFirst('/api/v1','');
      requests.add('${req.method} $path');
      if(path=='/auth/login')return response({'access_token':'test-token','user':{'role':'rider','id':'u1'}});
      expect(req.headers['authorization'],'Bearer test-token');
      if(['/rides','/payments/intents','/places','/support'].contains(path))return response([]);
      if(path=='/notifications'){
        final filtered=data.where((n)=>req.url.queryParameters['unread_only']!='true'||n['read_at']==null).toList();
        final before=req.url.queryParameters['before_id'];
        final offset=before==null?0:filtered.indexWhere((n)=>n['id']==before)+1;
        final page=filtered.skip(offset).take(2).toList();
        return response({'items':page,'unread_count':unread(),'next_before_id':offset+page.length<filtered.length?page.last['id']:null});
      }
      if(path=='/notifications/unread-count')return response({'unread_count':unread()});
      if(path=='/notifications/read-all'){
        for(final value in data){value['read_at']='2026-12-28T12:05:00Z';}
        return response({'updated_count':3,'unread_count':unread()});
      }
      if(path.startsWith('/notifications/')&&path.endsWith('/read')){
        final id=path.split('/')[2];
        final n=data.singleWhere((n)=>n['id']==id);
        n['read_at']='2026-12-28T12:01:00Z';
        return response(n);
      }
      return response({'detail':'route not found'},404);
    }));
    final c=RiderController(api);
    addTearDown(c.dispose);
    expect(await c.signIn('rider@example.test','password'),true);
    expect(c.unreadNotificationCount,3);
    expect(c.notifications.map((n)=>n.id),['n3','n2']);
    expect(c.nextNotificationCursor,'n2');
    await c.refreshNotifications(append:true);
    expect(c.notifications.map((n)=>n.id),['n3','n2','n1']);
    expect(c.nextNotificationCursor,isNull);
    expect(await c.markNotificationRead(c.notifications.first),true);
    expect(c.notifications.first.unread,false);
    expect(c.unreadNotificationCount,2);
    await c.refreshNotifications(unreadOnly:true);
    expect(c.notifications.map((n)=>n.id),['n2','n1']);
    expect(await c.markAllNotificationsRead(),true);
    expect(c.notifications,isEmpty);
    expect(c.unreadNotificationCount,0);
    await c.refreshNotifications(unreadOnly:false);
    expect(c.notifications.every((n)=>!n.unread),true);
    expect(requests,contains('POST /notifications/n3/read'));
    expect(requests,contains('POST /notifications/read-all'));
    c.signOut();
    expect(c.notifications,isEmpty);
    expect(c.unreadNotificationCount,isNull);
  });

  test('a failed or malformed count does not become a fake zero', () async {
    var failed=false;
    final api=RiderApi(baseUrl:'https://example.test/api/v1',client:MockClient((req) async {
      if(req.url.path.endsWith('/notifications/unread-count')) {
        return failed?response({'unexpected':'count missing'}):response({'unread_count':7});
      }
      return response({'items':[item('n1','Trip update')],'unread_count':7,'next_before_id':null});
    }));
    final c=RiderController(api)..user={'id':'u1','role':'rider'};
    addTearDown(c.dispose);
    await c.refreshNotifications();
    expect(c.unreadNotificationCount,7);
    failed=true;
    await c.refreshNotificationCount();
    expect(c.unreadNotificationCount,7);
    expect(c.notificationCountStale,true);
  });

  test('notification requests from old auth session cannot restore cleared data', () async {
    final started=Completer<void>();
    final delayed=Completer<http.Response>();
    final api=RiderApi(baseUrl:'https://example.test/api/v1',client:MockClient((req) {
      if(!started.isCompleted)started.complete();
      return delayed.future;
    }));
    final c=RiderController(api)..user={'id':'old-user','role':'rider'};
    addTearDown(c.dispose);
    final future=c.refreshNotifications();
    await started.future;
    c.signOut();
    delayed.complete(response({'items':[item('old','Old account notification')],'unread_count':1,'next_before_id':null}));
    await future;
    expect(c.notifications,isEmpty);
    expect(c.unreadNotificationCount,isNull);
    expect(c.notificationsLoaded,false);
    expect(c.notificationLoading,false);
  });

  testWidgets('inbox visibly marks individual notice read at large text scale', (tester) async {
    final notice=item('n1','Ride accepted');
    final api=RiderApi(baseUrl:'https://example.test/api/v1',client:MockClient((req) async {
      if(req.url.path.endsWith('/n1/read')) {
        notice['read_at']='2026-12-28T12:01:00Z';
        return response(notice);
      }
      if(req.url.path.endsWith('/unread-count'))return response({'unread_count':notice['read_at']==null?1:0});
      return response({'items':[notice],'unread_count':notice['read_at']==null?1:0,'next_before_id':null});
    }));
    final c=RiderController(api)..user={'id':'u1','role':'rider'};
    addTearDown(c.dispose);
    tester.view.physicalSize=const Size(360,740);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      builder:(context, child)=>MediaQuery(data:MediaQuery.of(context).copyWith(textScaler:const TextScaler.linear(1.8)),child:child!),
      home:NotificationInboxScreen(controller:c),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Ride accepted'),findsOneWidget);
    expect(find.text('1 unread'),findsOneWidget);
    await tester.ensureVisible(find.text('Mark read'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark read'));
    await tester.pumpAndSettle();
    expect(c.unreadNotificationCount,0);
    await tester.drag(find.byType(ListView),const Offset(0,900));
    await tester.pumpAndSettle();
    expect(find.text('0 unread'),findsOneWidget);
    expect(find.text('Mark read'),findsNothing);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

