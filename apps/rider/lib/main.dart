import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:ride_maps/ride_maps.dart';
import 'package:wall_street_design/wall_street_design.dart';
import 'package:wall_street_design/ride_rider_components.dart';
import 'package:wall_street_design/ride_rider_motion.dart';
import 'package:wall_street_design/ride_map_chrome.dart';
import 'api.dart';
import 'controller.dart';
part 'extra.dart';
part 'notification_inbox.dart';
part 'delivery_customer.dart';
part 'business_customer.dart';
part 'food_customer.dart';

const demoLoginEnabled = bool.fromEnvironment('DEMO_MODE') || bool.fromEnvironment('RIDE_DEMO_MODE');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(RiderApp(api: RiderApi()));
}

class RiderApp extends StatefulWidget {
  const RiderApp({super.key, required this.api});
  final RiderApi api;
  @override
  State<RiderApp> createState() => _RiderAppState();
}

class _RiderAppState extends State<RiderApp> with WidgetsBindingObserver {
  late final RiderController controller = RiderController(widget.api);
  bool darkMode=false;
  void toggleTheme()=>setState(()=>darkMode=!darkMode);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    controller.onForegroundChanged(state == AppLifecycleState.resumed);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Wall Street Rides',
    theme: riderPremiumThemeData(Brightness.light),
    darkTheme: riderPremiumThemeData(Brightness.dark),
    themeMode: darkMode?ThemeMode.dark:ThemeMode.light,
    home: ListenableBuilder(
      listenable: controller,
      builder: (context, _) => controller.user == null
          ? AuthScreen(controller: controller)
          : controller.isBusinessUser?BusinessShell(controller:controller,darkMode:darkMode,onToggleTheme:toggleTheme):RiderShell(controller:controller,darkMode:darkMode,onToggleTheme:toggleTheme),
    ),
  );
  @override
  void dispose() { WidgetsBinding.instance.removeObserver(this); controller.dispose(); super.dispose(); }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.controller});
  final RiderController controller;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final formKey = GlobalKey<FormState>();
  final name = TextEditingController(), email = TextEditingController(), password = TextEditingController(), phone = TextEditingController();
  bool register = false, obscured = true;
  RiderController get c => widget.controller;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: formKey,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  WsAppear(spec:WsMotion.enter,animateOnMount:true,child:const WsRiderBrandMark()),
                  const SizedBox(height: WsSpace.s600),
                  WsRiderSectionHeader(
                    eyebrow:register?'New rider / registration':'Rider / secure access',
                    title:register?'Create your rider account':'Your ride, on your terms.',
                    subtitle:register?'Book, track, and manage rides in one place.':'Sign in to book your next ride.',
                  ),
                  const SizedBox(height: 24),
                  if (register) ...[
                    WsRiderFormField(controller: name, textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.name], decoration: const InputDecoration(labelText:'Full name', prefixIcon:Icon(Icons.person_outline)), validator:(v) => (v?.trim().length ?? 0)<2 ? 'Enter your name' : null),
                    const SizedBox(height: 12),
                  ],
                  WsRiderFormField(controller:email, keyboardType:TextInputType.emailAddress, textInputAction:TextInputAction.next, autofillHints:const [AutofillHints.email], decoration:const InputDecoration(labelText:'Email',prefixIcon:Icon(Icons.mail_outline)), validator:(v) => !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v?.trim() ?? '') ? 'Enter a valid email' : null),
                  const SizedBox(height:12),
                  if(register) ...[
                    WsRiderFormField(controller:phone, keyboardType:TextInputType.phone, textInputAction:TextInputAction.next, autofillHints:const [AutofillHints.telephoneNumber], decoration:const InputDecoration(labelText:'Phone (optional)',prefixIcon:Icon(Icons.phone_outlined))),
                    const SizedBox(height:12),
                  ],
                  WsRiderFormField(controller:password, obscureText:obscured, autofillHints:[register? AutofillHints.newPassword: AutofillHints.password], decoration:InputDecoration(labelText:'Password', prefixIcon:const Icon(Icons.lock_outline), suffixIcon:WsRiderIconButton(tooltip:obscured?'Show password':'Hide password',onPressed:()=>setState(()=>obscured=!obscured),icon:Icon(obscured?Icons.visibility_outlined:Icons.visibility_off_outlined))), validator:(v)=>(v?.length??0)<(register?8:1) ? 'Enter ${register?'at least 8 characters':'your password'}' : null, onFieldSubmitted:(_)=>submit()),
                  const SizedBox(height:20),
                  if(c.error!=null) ...[StatusBanner(message:c.error!, error:true),const SizedBox(height:12)],
                  if(c.busy) const Center(child:WsRiderCircularProgress()) else WsButton(kind:WsButtonKind.primary,label:register?'Create account':'Sign in',onPressed:submit,fullWidth:true),
                  const SizedBox(height:10),
                  WsRiderTextButton(onPressed:c.busy?null:()=>setState(()=>register=!register),child:Text(register?'Already registered? Sign in':'New here? Create an account')),
                  if(demoLoginEnabled)...[
                    const WsRiderDivider(height:28),
                    WsRiderOutlinedButton.icon(onPressed:c.busy?null:(){email.text='rider@example.test';password.clear();},icon:const Icon(Icons.science_outlined),label:const Text('Fill demo rider email')),
                    const SizedBox(height:WsSpace.s200),
                    WsRiderOutlinedButton.icon(onPressed:c.busy?null:(){email.text='business@example.test';password.clear();},icon:const Icon(Icons.business_outlined),label:const Text('Fill demo business manager email')),
                    const SizedBox(height:WsSpace.s200),
                    WsRiderOutlinedButton.icon(onPressed:c.busy?null:(){email.text='employee@example.test';password.clear();},icon:const Icon(Icons.badge_outlined),label:const Text('Fill demo business member email')),
                    const SizedBox(height:8),
                    Text('Test account works only if demo mode is enabled on your server. No real charges are made.',style:Theme.of(context).textTheme.bodySmall,textAlign:TextAlign.center),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
  Future<void> submit() async {
    if(c.busy || !(formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    if(register) { await c.signUp(name.text.trim(),email.text.trim(),password.text,phone.text.trim());}
    else {await c.signIn(email.text.trim(),password.text);}
  }
  @override
  void dispose(){name.dispose();email.dispose();password.dispose();phone.dispose();super.dispose();}
}

class StatusBanner extends StatelessWidget {
  const StatusBanner({super.key,required this.message,this.error=false});
  final String message;
  final bool error;
  @override
  Widget build(BuildContext context)=>Semantics(liveRegion:true,child:WsBanner(
    message:message,tone:error?WsTone.negative:WsTone.info,
    icon:error?Icons.error_outline:Icons.info_outline,
  ));
}

class RiderShell extends StatefulWidget {
  const RiderShell({super.key,required this.controller,required this.darkMode,required this.onToggleTheme});
  final RiderController controller;
  final bool darkMode;
  final VoidCallback onToggleTheme;
  @override
  State<RiderShell> createState()=>_RiderShellState();
}

class _RiderShellState extends State<RiderShell> {
  int index=0;
  RiderController get c=>widget.controller;

  Future<void> openService(String service)async{
    if(service=='food'){
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>FoodCustomerPage(controller:c)));
      return;
    }
    if(service=='inbox'){
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>NotificationInboxScreen(controller:c)));
      return;
    }
    if(service=='business'){
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(
        title:const Text('Open business workspace?'),
        content:const Text('Business travel requires an approved business manager or member account. Sign out of this rider account and use your business login. Existing ride records remain on the server.'),
        actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Stay here')),
          WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Switch account'))],
      ));
      if(yes==true&&mounted)c.signOut();
      return;
    }
    final next=switch(service){'send'=>1,'trips'=>2,'wallet'=>3,'account'=>4,_=>0};
    if(mounted)setState(()=>index=next);
    if(next!=0)unawaited(c.refresh());
  }

  @override
  Widget build(BuildContext context){
    final phone=MediaQuery.sizeOf(context).width<600;
    final fullMap=phone&&index==0;
    const labels=['Ride','Send','Trips','Wallet','Account'];
    final children=<Widget>[
      BookingScreen(controller:c,onOpenService:openService,onToggleTheme:widget.onToggleTheme),
      CustomerDeliveryScreen(controller:c,active:index==1,showFood:true),
      HistoryScreen(controller:c),
      PaymentsScreen(controller:c),
      AccountScreen(controller:c,darkMode:widget.darkMode,onToggleTheme:widget.onToggleTheme),
    ];
    return Scaffold(
      extendBody:fullMap,
      extendBodyBehindAppBar:fullMap,
      resizeToAvoidBottomInset:!fullMap,
      appBar:fullMap?null:WsRiderAppBar(
        title:Row(children:[
          if(phone)WsRiderIconButton(tooltip:'Back to ride map',icon:const Icon(Icons.arrow_back_rounded),onPressed:()=>openService('ride'))
          else Icon(Icons.route_rounded,color:context.ws.contentAccent),
          const SizedBox(width:WsSpace.s200),
          Flexible(child:Text(phone?labels[index]:'Wall Street Rides',overflow:TextOverflow.ellipsis)),
        ]),
        actions:[NotificationBell(controller:c),WsRiderIconButton(tooltip:'Refresh from server',onPressed:c.busy||c.checking?null:(){c.refresh();c.refreshNotificationCount();},icon:const Icon(Icons.refresh)),const SizedBox(width:8)],
      ),
      body:SafeArea(top:false,bottom:phone&&!fullMap,child:Column(children:[
        if(!fullMap&&c.error!=null)
          Padding(padding:const EdgeInsets.fromLTRB(12,4,12,4),child:StatusBanner(message:c.error!,error:true)),
        if(!fullMap&&(c.busy||c.checking))const WsRiderLinearProgress(),
        Expanded(child:WsRideMotionTabs(index:index,children:children)),
      ])),
      // On phones services open via floating map launcher; there is no
      // persistent bottom navigation strip. Keep the desktop navigation.
      bottomNavigationBar:phone?null:WsBottomNavigation(
        index:index,onChanged:(i){setState(()=>index=i);if(i!=0)c.refresh();},
        items:const [
          WsNavItem(icon:Icons.directions_car_outlined,activeIcon:Icons.directions_car_filled,label:'Ride'),
          WsNavItem(icon:Icons.local_shipping_outlined,activeIcon:Icons.local_shipping,label:'Send'),
          WsNavItem(icon:Icons.receipt_long_outlined,activeIcon:Icons.receipt_long,label:'Trips'),
          WsNavItem(icon:Icons.wallet_outlined,activeIcon:Icons.wallet,label:'Wallet'),
          WsNavItem(icon:Icons.person_outline,activeIcon:Icons.person,label:'Account'),
        ],
      ),
    );
  }
}

const _geoUrl=String.fromEnvironment('GEOCODING_URL');
const _routeUrl=String.fromEnvironment('ROUTING_URL');
const _tileUrl=String.fromEnvironment('TILE_URL_TEMPLATE');
const _tileAttribution=String.fromEnvironment('TILE_ATTRIBUTION');
const _mapProvider=String.fromEnvironment('MAP_PROVIDER');
const _mapboxToken=String.fromEnvironment('MAPBOX_PUBLIC_TOKEN');
const _mapboxProfile=String.fromEnvironment('MAPBOX_PROFILE',defaultValue:'driving');
const _mapboxLanguage=String.fromEnvironment('MAPBOX_LANGUAGE',defaultValue:'en');
const _mapboxCountry=String.fromEnvironment('MAPBOX_COUNTRY');
const _mapboxStyleOwner=String.fromEnvironment('MAPBOX_STYLE_OWNER',defaultValue:'mapbox');
const _mapboxStyleId=String.fromEnvironment('MAPBOX_STYLE_ID',defaultValue:'dark-v11');
const _mapboxPermanentGeocoding=bool.fromEnvironment('MAPBOX_PERMANENT_GEOCODING');
const _mapboxUseSearchBox=bool.fromEnvironment('MAPBOX_USE_SEARCH_BOX');
bool get mapboxSelected=>_mapProvider.toLowerCase()=='mapbox';
bool get mapboxConfigured=>mapboxSelected&&_mapboxToken.startsWith('pk.');
bool get demoGeo=>mapboxSelected?!mapboxConfigured:_geoUrl.isEmpty||_routeUrl.isEmpty;
RideGeoService configuredGeo()=>mapboxConfigured?RideGeoService.mapbox(
  publicToken:_mapboxToken,
  profile:_mapboxProfile,
  language:_mapboxLanguage,
  country:_mapboxCountry.isEmpty?null:_mapboxCountry,
  permanentGeocoding:_mapboxPermanentGeocoding,
  useSearchBox:_mapboxUseSearchBox,
):demoGeo?RideGeoService.demo():RideGeoService.network(geocodingEndpoint:Uri.parse(_geoUrl),routingEndpoint:Uri.parse(_routeUrl));
TileConfig? get configuredTiles=>mapboxConfigured?TileConfig.mapbox(publicToken:_mapboxToken,styleOwner:_mapboxStyleOwner,styleId:_mapboxStyleId)
  :mapboxSelected||_tileUrl.isEmpty||_tileAttribution.isEmpty?null:TileConfig(urlTemplate:_tileUrl,attribution:_tileAttribution);
GeoPoint point(Place p)=>GeoPoint(p.lat,p.lng);
String typeTitle(String type)=>switch(type){'xl'=>'XL','premium'=>'Premium',_=>'Standard'};
IconData typeIcon(String type)=>switch(type){'xl'=>Icons.airport_shuttle_outlined,'premium'=>Icons.directions_car_filled,_=>Icons.directions_car_outlined};
String statusTitle(String status)=>switch(status){
  'requested'=>'Finding a nearby driver',
  'accepted'=>'Driver is on the way',
  'arrived'=>'Your driver has arrived',
  'in_progress'=>'You are on your ride',
  'completed'=>'Ride complete',
  'cancelled'=>'Ride cancelled',
  _=>status.replaceAll('_',' ')
};

Widget contentWidth(Widget child) => Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:900),child:child));

class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key,required this.controller,this.onOpenService,this.onToggleTheme});
  final RiderController controller;
  final ValueChanged<String>? onOpenService;
  final VoidCallback? onToggleTheme;
  @override
  State<BookingScreen> createState()=>_BookingScreenState();
}
class _BookingScreenState extends State<BookingScreen>{
  Place? pickup,dropoff;
  List<GeoPoint> routePoints=[];
  bool routeEstimated=false,loadingFares=false;
  int fareGeneration=0;
  final DraggableScrollableController phoneSheet=DraggableScrollableController();
  final ValueNotifier<double> phoneSheetExtent=ValueNotifier(.20);
  bool bookingStarted=false,servicesOpen=false,quoteRouteExpanded=false;
  String? presentedRideId,presentedRideStatus;
  String? quoteError;
  Map<String,Fare> fares={};
  String selected='standard';
  final geo = configuredGeo();
  RiderController get c=>widget.controller;

  @override
  void initState(){
    super.initState();
    phoneSheet.addListener(syncPhoneSheet);
  }

  void syncPhoneSheet(){
    if(!mounted||!phoneSheet.isAttached)return;
    // Scrollable notifications may be delivered after layout. Coalesce the
    // visible map height update into the next frame rather than rebuilding
    // the entire booking screen while the sheet is being laid out.
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(mounted&&phoneSheet.isAttached){
        final next=phoneSheet.size;
        if((phoneSheetExtent.value-next).abs()>.001)phoneSheetExtent.value=next;
      }
    });
  }

  Future<void> snapPhone(double extent)async{
    if(!mounted||!phoneSheet.isAttached)return;
    final motion=WsMotion.sheet.resolve(context);
    if(motion.isReduced||motion.duration==Duration.zero){phoneSheet.jumpTo(extent);return;}
    await phoneSheet.animateTo(extent,duration:motion.duration,curve:motion.curve);
  }

  Future<void> revealNewRide(String rideId)async{
    if(!mounted||!phoneSheet.isAttached||c.current?.id!=rideId)return;
    final motion=WsMotion.sheet.resolve(context);
    // Briefly reset the contextual surface to its bottom edge, leaving
    // the full map and one-shot pickup camera focus unobscured, before
    // the new ride status rises into view. Never replay on polling.
    if(!motion.isReduced&&phoneSheet.size>.33)await snapPhone(.14);
    if(mounted&&phoneSheet.isAttached&&c.current?.id==rideId)await snapPhone(.32);
  }

  @override
  void dispose(){
    phoneSheet.removeListener(syncPhoneSheet);
    phoneSheet.dispose();
    phoneSheetExtent.dispose();
    super.dispose();
  }

  void discardPhonePlan(){
    if(c.current!=null)return;
    setState((){
      bookingStarted=false;quoteRouteExpanded=false;pickup=null;dropoff=null;fares={};routePoints=[];
      loadingFares=false;quoteError=null;routeEstimated=false;++fareGeneration;
    });
    unawaited(snapPhone(.20));
  }

  Future<void> chooseLocation(bool isPickup) async{
    if(!bookingStarted&&mounted)setState(()=>bookingStarted=true);
    final place=await showWsRiderBottomSheet<Place>(context:context,isScrollControlled:true,useSafeArea:true,builder:(context)=>PlaceSearchSheet(geo:geo,title:isPickup?'Choose pickup':'Choose destination',initial:isPickup?pickup:dropoff,savedPlaces:c.savedPlaces));
    if(place!=null&&mounted){setState(() {if(isPickup){pickup=place;}else{dropoff=place;}fares={};quoteError=null;routePoints=[];});await loadFares();}
  }
  Future<void> loadFares() async{
    final from=pickup,to=dropoff,version=++fareGeneration;
    if(from==null||to==null){if(mounted)setState(()=>loadingFares=false);return;}
    if((from.lat-to.lat).abs()<.000001&&(from.lng-to.lng).abs()<.000001){
      setState((){quoteError='Choose different pickup and destination points.';loadingFares=false;});
      return;
    }
    setState((){loadingFares=true;quoteError=null;fares={};});
    bool current()=>mounted&&fareGeneration==version&&pickup==from&&dropoff==to;
    try{
      final result=await Future.wait(['standard','xl','premium'].map((t)async=>MapEntry(t,await c.api.estimate(from,to,t))));
      if(!current())return;
      setState((){fares=Map.fromEntries(result);quoteRouteExpanded=false;});
      if(phoneSheet.isAttached&&phoneSheet.size<.60)unawaited(snapPhone(.70));
      try{
        final route=await geo.route(point(from),point(to));
        if(current())setState((){routePoints=route.points;routeEstimated=route.simulated;});
      }catch(_){
        if(current())setState((){routePoints=[point(from),point(to)];routeEstimated=true;});
      }
    }catch(e){if(current())setState(()=>quoteError=e.toString());}
    finally{if(current())setState(()=>loadingFares=false);}
  }

  @override
  Widget build(BuildContext context){
    final current=c.current;
    final phoneViewport=MediaQuery.sizeOf(context).width<600;
    if(current!=null&&!phoneViewport)return ActiveRideScreen(controller:c,ride:current);
    // Keep the same phone map mounted when a request is confirmed. Only
    // the edge-origin surface changes from new-booking to ride status.
    if(phoneViewport&&presentedRideId!=current?.id){
      final previous=presentedRideId;
      presentedRideId=current?.id;
      presentedRideStatus=current?.status;
      if(current==null&&previous!=null){
        pickup=null;dropoff=null;fares={};routePoints=[];routeEstimated=false;
        bookingStarted=false;servicesOpen=false;quoteError=null;
      }
      final target=current == null ? .20 : current.active ? .32 : .55;
      final requestedId=current?.status=='requested'?current?.id:null;
      WidgetsBinding.instance.addPostFrameCallback((_){
        if(mounted&&phoneSheet.isAttached){
          if(requestedId!=null){unawaited(revealNewRide(requestedId));}
          else {unawaited(snapPhone(target));}
        }
      });
    }else if(phoneViewport&&current!=null&&presentedRideStatus!=current.status){
      presentedRideStatus=current.status;
      if(!current.active)WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted&&phoneSheet.isAttached)unawaited(snapPhone(.55));});
    }
    final from=current?.pickup??pickup,to=current?.dropoff??dropoff;
    final markers=<RideMarker>[
      if(from!=null)RideMarker(id:'pickup',point:point(from),label:from.address,kind:RideMarkerKind.pickup),
      if(to!=null)RideMarker(id:'dropoff',point:point(to),label:to.address,kind:RideMarkerKind.dropoff),
    ];
    final fare=fares[selected];
    final firstName=(c.user?['name']??'Rider').toString().split(' ').first;
    final ws=context.ws;

    Future<void> setMapPin(GeoPoint p)async{
      if(!bookingStarted)setState(()=>bookingStarted=true);
      if(phoneSheet.isAttached&&phoneSheet.size<.32)unawaited(snapPhone(.46));
      final isPickup=pickup==null;
      final address='Map pin (${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)})';
      if(!mounted)return;
      final ok=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(
        title:Text(isPickup?'Set pickup here?':'Set destination here?'),
        content:Text(address),
        actions:[
          WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
          WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Use pin')),
        ],
      ));
      if(ok==true&&mounted){
        setState((){
          final place=Place(address,p.latitude,p.longitude);
          if(isPickup){pickup=place;}else{dropoff=place;}
          fares={};routePoints=[];
        });
        await loadFares();
      }
    }

    Future<void> confirmRide()async{
      if(from==null||to==null||fare==null||c.busy)return;
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(
        title:const Text('Confirm your ride'),
        content:Text('${from.address}\n→ ${to.address}\n\n${money(fare.fareCents,fare.currency)} estimated • test payment'),
        actions:[
          WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Not now')),
          WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirm request')),
        ],
      ));
      if(yes==true&&mounted)await c.book(from,to,selected);
    }

    Widget header()=>WsRiderSectionHeader(
      eyebrow:'Wall Street / Rider',
      title:'Where to, $firstName?',
      subtitle:'Plan your trip, compare fares and follow each step from pickup to arrival.',
      trailing:const WsBadge(label:'RIDER',tone:WsTone.accent),
    );

    Widget routeStop({required String label,required String detail,required IconData icon,required VoidCallback onTap}) =>
      Semantics(button:true,label:'$detail: $label',excludeSemantics:true,onTap:onTap,child:Material(
        type:MaterialType.transparency,
        child:InkWell(
          borderRadius:BorderRadius.circular(WsRadius.r300),
          onTap:onTap,
          child:ConstrainedBox(constraints:const BoxConstraints(minHeight:64),child:Padding(
            padding:const EdgeInsets.symmetric(horizontal:WsSpace.s300,vertical:WsSpace.s200),
            child:Row(children:[
              Container(width:38,height:38,decoration:BoxDecoration(
                color:ws.accent.withValues(alpha:.10),borderRadius:BorderRadius.circular(WsRadius.r200)),
                child:Icon(icon,size:21,color:ws.contentAccent)),
              const SizedBox(width:WsSpace.s300),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text(detail.toUpperCase(),style:WsType.labelSmall.copyWith(color:ws.contentSecondary,letterSpacing:.8)),
                const SizedBox(height:3),
                Text(label,maxLines:2,overflow:TextOverflow.ellipsis,style:WsType.labelMedium.copyWith(color:ws.contentPrimary,fontWeight:FontWeight.w700)),
              ])),
              Icon(Icons.chevron_right_rounded,color:ws.contentSecondary),
            ]),
          )),
        ),
      ));

    Widget routeSurface({required Widget child})=>Container(
      padding:const EdgeInsets.all(WsSpace.s200),
      decoration:BoxDecoration(
        color:ws.backgroundTertiary,
        borderRadius:BorderRadius.circular(WsRadius.r300),
        border:Border.all(color:ws.borderOpaque)),
      child:child,
    );

    List<Widget> plannerControls({bool compact=false,bool stickyCta=false})=>[
      if(compact)
        Row(children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(fares.isNotEmpty&&!quoteRouteExpanded?'02 / FARE OPTIONS':'01 / BOOKING',style:WsType.labelSmall.copyWith(color:ws.contentAccent,fontWeight:FontWeight.w700,letterSpacing:1)),
            Text(fares.isNotEmpty&&!quoteRouteExpanded?'Choose your ride':'Plan your ride',style:WsType.headingSmall.copyWith(color:ws.contentPrimary,fontWeight:FontWeight.w800)),
          ])),
          ValueListenableBuilder<double>(
            valueListenable:phoneSheetExtent,
            builder:(context,extent,_)=>WsRiderIconButton(
              tooltip:extent>.40?'Show more map':'Expand booking controls',
              onPressed:()=>snapPhone(extent>.40 ? .20 : .70),
              icon:Icon(extent>.40?Icons.expand_more:Icons.expand_less),
            ),
          ),
          WsRiderIconButton(tooltip:'Discard ride plan',icon:const Icon(Icons.close_rounded),onPressed:c.busy?null:discardPhonePlan),
        ])
      else const WsRiderSectionHeader(eyebrow:'01 / Route setup',title:'Plan your ride',
        subtitle:'Choose pickup and destination. Get your price from the server.'),
      const SizedBox(height:WsSpace.s300),
      if(compact&&fares.isNotEmpty&&!quoteRouteExpanded)
        routeSurface(child:Padding(padding:const EdgeInsets.symmetric(horizontal:WsSpace.s200),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[
            Icon(Icons.alt_route_rounded,color:ws.contentAccent,size:20),
            const SizedBox(width:WsSpace.s200),
            Expanded(child:Text('Your route',style:WsType.labelMedium.copyWith(color:ws.contentPrimary,fontWeight:FontWeight.w700))),
            WsRiderTextButton(onPressed:()=>setState(()=>quoteRouteExpanded=true),child:const Text('Edit route')),
          ]),
          Text(from?.address??'',maxLines:1,overflow:TextOverflow.ellipsis,style:WsType.paragraphSmall.copyWith(color:ws.contentSecondary)),
          const SizedBox(height:4),
          Text(to?.address??'',maxLines:1,overflow:TextOverflow.ellipsis,style:WsType.labelMedium.copyWith(color:ws.contentPrimary)),
        ])))
      else ...[
      routeSurface(child:Column(children:[
        routeStop(label:from?.address??'Pickup location',detail:'Pickup',icon:Icons.radio_button_checked,onTap:()=>chooseLocation(true)),
        const WsRiderDivider(height:WsSpace.s100,indent:WsSpace.s600,endIndent:WsSpace.s400),
        routeStop(label:to?.address??'Where to?',detail:'Destination',icon:Icons.location_on_outlined,onTap:()=>chooseLocation(false)),
        if(from!=null&&to!=null)Align(alignment:Alignment.centerRight,child:WsRiderTextButton.icon(
          onPressed:loadingFares?null:()async{setState((){pickup=to;dropoff=from;fares={};routePoints=[];});await loadFares();},
          icon:const Icon(Icons.swap_vert),label:const Text('Swap stops'))),
      ])),
      if(from!=null||to!=null)
        Wrap(spacing:WsSpace.s200,runSpacing:WsSpace.s100,children:[
          if(from!=null)WsRiderTextButton.icon(onPressed:c.busy?null:()=>showSavePlace(context,c,from),icon:const Icon(Icons.bookmark_add_outlined),label:const Text('Save pickup')),
          if(to!=null)WsRiderTextButton.icon(onPressed:c.busy?null:()=>showSavePlace(context,c,to),icon:const Icon(Icons.bookmark_add_outlined),label:const Text('Save destination')),
        ]),
      if(compact&&fares.isNotEmpty&&quoteRouteExpanded)
        Align(alignment:Alignment.centerRight,child:WsRiderTextButton(onPressed:()=>setState(()=>quoteRouteExpanded=false),child:const Text('Done editing'))),
      ],
      const SizedBox(height:WsSpace.s400),
      if(loadingFares)...[
        const WsProgressBar(label:'Getting current fares',value:null),
        const SizedBox(height:WsSpace.s200),
        const WsRideFareSkeleton(),
        const SizedBox(height:WsSpace.s300),
      ],
      if(quoteError!=null)...[
        StatusBanner(message:quoteError!,error:true),
        Align(alignment:Alignment.centerRight,child:WsRiderTextButton(onPressed:loadingFares?null:loadFares,child:const Text('Retry fare estimate'))),
      ],
      if(fares.isNotEmpty)...[
        if(!compact||quoteRouteExpanded)
          const WsRiderSectionHeader(eyebrow:'02 / Vehicle',title:'Choose a ride',subtitle:'Prices are server estimates.')
        else
          Text('Compare vehicle options · server estimates',style:WsType.paragraphSmall.copyWith(color:ws.contentSecondary)),
        const SizedBox(height:WsSpace.s200),
        WsStagger(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:WsStagger.items([
          for(final type in ['standard','xl','premium'])
            WsRiderFareTile(
              label:typeTitle(type), icon:typeIcon(type), price:money(fares[type]!.fareCents,fares[type]!.currency),
              description:type=='xl'?'Extra room for up to 6 riders':type=='premium'?'Premium comfort for up to 4 riders':'Everyday rides for up to 4 riders',
              selected:selected==type,onPressed:c.busy?null:()=>setState(()=>selected=type),
            ),
        ]))),
        const SizedBox(height:WsSpace.s300),
        if(fare!=null)Wrap(spacing:WsSpace.s100,runSpacing:WsSpace.s100,children:[
          WsBadge(label:'${fare.durationMin.round()} MIN EST.',tone:WsTone.neutral),
          WsBadge(label:'${fare.distanceKm.toStringAsFixed(1)} KM',tone:WsTone.neutral),
          WsBadge(label:money(fare.fareCents,fare.currency),tone:WsTone.accent),
        ]),
        const SizedBox(height:WsSpace.s300),
        const StatusBanner(message:'Local test payment only. Booking authorizes a simulated payment; no real card details or charges.'),
        const SizedBox(height:WsSpace.s400),
        if(fare!=null&&!stickyCta)WsButton(kind:WsButtonKind.primary,label:'Request ${typeTitle(selected)} · ${money(fare.fareCents,fare.currency)}',
          fullWidth:true,onPressed:c.busy?null:confirmRide),
      ]else if(from==null||to==null)
        const StatusBanner(message:'Select pickup and destination to get fare estimates from the server.'),
    ];

    Widget mapPanel(double mapHeight)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      WsRiderSectionHeader(
        eyebrow:'Route overview',title:'Your pickup and destination',
        subtitle: configuredTiles==null?'Local schematic preview. Tap a pin to choose a location.':'Map provider configured. Tap to set an independent location pin.',
      ),
      const SizedBox(height:WsSpace.s300),
      WsRiderMapHero(
        statusLabel:configuredTiles==null?'SCHEMATIC MAP':'MAP PROVIDER',
        child:SizedBox(height:mapHeight,child:RideMap(
          markers:markers,route:routePoints,simulatedRoute:routeEstimated,
          tileConfig:configuredTiles,center:routePoints.isNotEmpty||markers.length>=2?null:from!=null?point(from):to!=null?point(to):null,onTap:setMapPin,
        )),
      ),
      const SizedBox(height:WsSpace.s200),
      Text(routeEstimated&&routePoints.isNotEmpty?'Schematic route preview • not navigation':
        configuredTiles==null?'Demo map • location pins are not live GPS.':'Use the search field or independently enter coordinates.',
        style:WsType.paragraphSmall.copyWith(color:ws.contentSecondary)),
      if(mapboxConfigured&&routePoints.isNotEmpty&&!routeEstimated)
        Text('Directions powered by Mapbox',style:WsType.labelSmall.copyWith(color:ws.contentSecondary)),
      if(mapboxSelected&&!mapboxConfigured)
        const StatusBanner(message:'Mapbox was selected but no valid public token is configured. Using local demo map and locations.'),
      const SizedBox(height:WsSpace.s200),
      if(from!=null||to!=null)WsRiderCard(child:Column(children:[
        if(from!=null)WsRiderListTile(title:Text(from.address),subtitle:const Text('Pickup'),leading:const Icon(Icons.radio_button_checked)),
        if(to!=null)WsRiderListTile(title:Text(to.address),subtitle:const Text('Destination'),leading:const Icon(Icons.location_on_outlined)),
      ])),
    ]);

    return LayoutBuilder(builder:(context,bounds){
      final wide=bounds.maxWidth>=980;
      if(wide){
        final mapHeight=(bounds.maxHeight-190).clamp(360.0,830.0).toDouble();
        final plannerWidth=bounds.maxWidth>=1280?440.0:385.0;
        return Center(child:ConstrainedBox(
          constraints:const BoxConstraints(maxWidth:1600),
          child:Padding(padding:const EdgeInsets.all(WsSpace.s400),child:Row(
            crossAxisAlignment:CrossAxisAlignment.start,children:[
              SizedBox(width:plannerWidth,child:SingleChildScrollView(
                padding:const EdgeInsets.only(bottom:WsSpace.s600),
                child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                  header(),const SizedBox(height:WsSpace.s500),
                  ...plannerControls(),
                ]),
              )),
              const SizedBox(width:WsSpace.s600),
              Expanded(child:SingleChildScrollView(
                padding:const EdgeInsets.only(bottom:WsSpace.s600),
                child:mapPanel(mapHeight),
              )),
            ],
          )),
        ));
      }
      // Edge-to-edge phone map: one continuously mounted, full-viewport map
      // underneath floating search/service chrome and a contextual bottom
      // ride surface. There is no persistent tab bar or framed map card.
      if(bounds.maxWidth<600&&bounds.maxHeight>=500){
        final sheetMotion=WsMotion.sheet.resolve(context);
        final expansionMotion=WsMotion.expand.resolve(context);
        final safe=MediaQuery.viewPaddingOf(context);
        final topChrome=safe.top+155;
        final maxExtent=(1-(topChrome+120)/bounds.maxHeight).clamp(.53,.70).toDouble();
        final middle = .46 < maxExtent ? .46 : maxExtent - .04;
        final targetSnap=.20;
        WidgetsBinding.instance.addPostFrameCallback((_){
          if(mounted&&phoneSheet.isAttached){
            final next=phoneSheet.size;
            if((phoneSheetExtent.value-next).abs()>.001)phoneSheetExtent.value=next;
          }
        });
        final active=current!=null;
        final exposedRoute = active && routePoints.isEmpty ? [point(current.pickup),point(current.dropoff)] : routePoints;
        final schematic=active&&routePoints.isEmpty?true:routeEstimated;
        final activeDriver=active?current.driverLocation:<String,dynamic>{};
        final hasDriver=active&&activeDriver['lat']!=null&&activeDriver['lng']!=null&&current.active;
        final driverPoint=hasDriver?GeoPoint(asDouble(activeDriver['lat']),asDouble(activeDriver['lng'])):null;
        final phoneMarkers=<RideMarker>[
          if(from!=null)RideMarker(id:'pickup',point:point(from),label:from.address,kind:RideMarkerKind.pickup),
          if(to!=null)RideMarker(id:'dropoff',point:point(to),label:to.address,kind:RideMarkerKind.dropoff),
          if(driverPoint!=null)RideMarker(id:'driver',point:driverPoint,label:'Assigned driver',kind:RideMarkerKind.driver),
        ];
        final serviceCount=c.unreadNotificationCount??0;

        Widget activeControls(Ride ride,{required bool compact}){
          final vehicle=asJson(ride.data['vehicle']);
          final driverAssigned=(ride.data['driver_name']??'').toString().isNotEmpty;
          return Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
            WsSwitcher(switchKey:ride.status,kind:WsSwitchKind.axisY,child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text(ride.status=='requested'?'NEW RIDE / REQUEST SENT':'RIDE / ${ride.active?'LIVE STATUS':'COMPLETE'}',
                  style:WsType.labelSmall.copyWith(color:ws.contentAccent,fontWeight:FontWeight.w800,letterSpacing:1)),
                const SizedBox(height:WsSpace.s100),
                Text(statusTitle(ride.status),style:WsType.headingSmall.copyWith(color:ws.contentPrimary,fontWeight:FontWeight.w800)),
                if(driverAssigned)Text('Driver: ${ride.data['driver_name']}',maxLines:1,overflow:TextOverflow.ellipsis,style:WsType.paragraphSmall.copyWith(color:ws.contentSecondary)),
              ])),
              const SizedBox(width:WsSpace.s100),
              WsBadge(label:ride.active?'ACTIVE':'ENDED',tone:ride.active?WsTone.accent:WsTone.neutral),
            ])),
            const SizedBox(height:WsSpace.s200),
            if(compact)...[
              if(ride.active)
                WsButton(label:'View ride details',kind:WsButtonKind.primary,fullWidth:true,
                  onPressed:()=>snapPhone(.52.clamp(.20,maxExtent).toDouble())),
              if(!ride.active)
                WsButton(label:'Book another ride',kind:WsButtonKind.primary,fullWidth:true,onPressed:c.dismissCurrent),
            ]else...[
              if(ride.status!='cancelled')TripTimeline(ride:ride),
              WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                WsRiderListTile(title:Text(ride.pickup.address),subtitle:const Text('Pickup'),leading:const Icon(Icons.radio_button_checked)),
                WsRiderListTile(title:Text(ride.dropoff.address),subtitle:const Text('Destination'),leading:const Icon(Icons.location_on_outlined)),
                if(driverAssigned)...[
                  const WsRiderDivider(),
                  Text('Assigned driver: ${ride.data['driver_name']}',style:WsType.labelMedium.copyWith(color:ws.contentPrimary)),
                  if(vehicle.isNotEmpty)Text('${vehicle['color']??''} ${vehicle['make']??''} ${vehicle['model']??''} • plate ${vehicle['plate']??'Unavailable'}'),
                ],
                if(driverPoint!=null)Text('Location last reported by driver · ${noticeDate(context,DateTime.tryParse((activeDriver['updated_at']??'').toString()))}',style:WsType.paragraphSmall.copyWith(color:ws.contentSecondary)),
                const SizedBox(height:WsSpace.s200),
                Text('Fare estimate · ${money(ride.fare.fareCents,ride.fare.currency)}',style:WsType.labelMedium.copyWith(color:ws.contentAccent)),
              ])),
              if(ride.active)...[
                Wrap(spacing:WsSpace.s200,runSpacing:WsSpace.s200,children:[
                  WsRiderOutlinedButton.icon(onPressed:()=>showSafety(context,c,ride),icon:const Icon(Icons.shield_outlined),label:const Text('Trip safety')),
                  if(ride.driverId.isNotEmpty)WsRiderOutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>TripChatScreen(controller:c,ride:ride))),icon:const Icon(Icons.chat_bubble_outline),label:const Text('Message driver')),
                ]),
                if(ride.status!='in_progress')WsRiderTextButton(onPressed:c.busy?null:()=>showCancel(context,c,ride),child:const Text('Cancel ride')),
              ],
              PaymentPanel(controller:c,ride:ride),
              if(ride.status=='completed'&&!c.ratedIds.contains(ride.id)&&ride.data['rating']==null)
                WsRiderOutlinedButton.icon(onPressed:c.busy?null:()=>showRating(context,c,ride),icon:const Icon(Icons.star_border),label:const Text('Rate your driver')),
              if(!ride.active)WsButton(label:'Book another ride',kind:WsButtonKind.primary,fullWidth:true,onPressed:c.dismissCurrent),
              if(schematic)Text('Route preview is schematic, not live navigation.',style:WsType.paragraphSmall.copyWith(color:ws.contentSecondary)),
              if(!schematic&&mapboxConfigured)Text('Directions powered by Mapbox',style:WsType.labelSmall.copyWith(color:ws.contentSecondary)),
            ],
          ]);
        }

        Future<void> openPhonePlace(bool first)async{
          if(!bookingStarted)setState(()=>bookingStarted=true);
          if(phoneSheet.isAttached&&phoneSheet.size<.32)unawaited(snapPhone(middle));
          await chooseLocation(first);
        }
        void selectService(String service){
          setState(()=>servicesOpen=false);
          if(service=='ride'){if(!active)unawaited(snapPhone(middle));return;}
          widget.onOpenService?.call(service);
        }
        void toggleServices(){
          setState(()=>servicesOpen=!servicesOpen);
          if(servicesOpen&&phoneSheet.isAttached&&phoneSheet.size>.28)unawaited(snapPhone(targetSnap));
        }

        return Stack(fit:StackFit.expand,children:[
          Positioned.fill(child:ValueListenableBuilder<double>(
            valueListenable:phoneSheetExtent,
            builder:(context,extent,_){
              final visibleTop=!active&&extent>.38?safe.top+78:topChrome;
              final visibleSheet=(bounds.maxHeight*extent).clamp(0.0,bounds.maxHeight-visibleTop-110).toDouble();
              final centerHint=exposedRoute.isNotEmpty||phoneMarkers.length>=2?null:from!=null?point(from):to!=null?point(to):null;
              return RideMap(
                markers:phoneMarkers,route:exposedRoute,simulatedRoute:schematic,tileConfig:configuredTiles,
                center:centerHint,
                contentPadding:EdgeInsets.fromLTRB(WsSpace.s400,visibleTop,WsSpace.s400,visibleSheet+WsSpace.s200),
                controlsPadding:EdgeInsets.fromLTRB(WsSpace.s300,visibleTop,WsSpace.s300,visibleSheet+WsSpace.s200),
                focusPoint:active?point(current.pickup):null,focusId:active?'rider-request-${current.id}':null,focusZoom:active?15.0:null,
                onTap:active||servicesOpen?null:setMapPin,
                interactive:!servicesOpen,
              );
            },
          )),
          // The line is attached to this surface's advancing top edge. The
          // surface grows from the bottom; the map itself is never resized.
          DraggableScrollableSheet(
            controller:phoneSheet,
            initialChildSize:targetSnap,minChildSize:.14,maxChildSize:maxExtent,
            snap:true,snapSizes:[targetSnap,middle],
            snapAnimationDuration:sheetMotion.isReduced||sheetMotion.duration==Duration.zero?const Duration(milliseconds:1):sheetMotion.duration,
            builder:(context,scrollController)=>ValueListenableBuilder<double>(
              valueListenable:phoneSheetExtent,builder:(context,extent,_){
                final compact=extent<.34;
                final dormant=!active&&!bookingStarted&&extent<=.27;
                final visibleFare=!active&&fare!=null&&fares.isNotEmpty;
                final bottomInset=safe.bottom;
                return Material(
                  color:ws.backgroundSecondary.withValues(alpha: dormant ? 0 : compact ? .93 : .98),
                  animationDuration:sheetMotion.isReduced?Duration.zero:sheetMotion.duration,
                  shape:dormant?null:RoundedRectangleBorder(
                    borderRadius:const BorderRadius.vertical(top:Radius.circular(WsRadius.r400)),
                    side:BorderSide(color:ws.borderOpaque),
                  ),
                  clipBehavior:dormant?Clip.none:Clip.antiAlias,
                  child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                    if(!dormant)Padding(padding:const EdgeInsets.symmetric(horizontal:WsSpace.s400),child:
                      WsRideEdgeLine(key:ValueKey(active?'ride-line-${current.id}':'new-ride-$bookingStarted'))),
                    Expanded(child:ListView(
                      key:const ValueKey('phone-booking-sheet'),
                      controller:scrollController,
                      physics:const AlwaysScrollableScrollPhysics(parent:ClampingScrollPhysics()),
                      padding:EdgeInsets.fromLTRB(WsSpace.s400,WsSpace.s200,WsSpace.s400,visibleFare?WsSpace.s100:bottomInset+WsSpace.s200),
                      keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
                      children:[
                        if(!dormant)Semantics(label:'Drag ride controls up or down',child:Center(child:Container(
                          height:WsSpace.s100,width:WsSpace.s1000,
                          margin:const EdgeInsets.only(bottom:WsSpace.s200),
                          decoration:BoxDecoration(color:ws.contentTertiary,borderRadius:BorderRadius.circular(WsRadius.pill)),
                        ))),
                        if(c.error!=null)StatusBanner(message:c.error!,error:true),
                        if(c.busy)const WsRiderLinearProgress(),
                        if(active)WsSwitcher(switchKey:'ride-${current.status}-$compact',kind:WsSwitchKind.axisY,child:activeControls(current,compact:compact))
                        else if(dormant)WsRideMapGlass(
                          padding:const EdgeInsets.all(WsSpace.s200),
                          child:Column(mainAxisSize:MainAxisSize.min,children:[
                            const WsRideEdgeLine(key:ValueKey('idle-new-ride-line')),
                            const SizedBox(height:WsSpace.s200),
                            Row(children:[
                              Expanded(child:Text('Your city, your way',maxLines:1,overflow:TextOverflow.ellipsis,
                                style:WsType.headingSmall.copyWith(color:ws.contentPrimary,fontWeight:FontWeight.w800))),
                              const SizedBox(width:8),
                              if(configuredTiles==null)const WsBadge(label:'LOCAL DEMO',tone:WsTone.neutral),
                            ]),
                            const SizedBox(height:WsSpace.s200),
                            WsButton(label:'New ride',kind:WsButtonKind.accent,fullWidth:true,leadingIcon:Icons.route_rounded,trailingIcon:Icons.keyboard_arrow_up_rounded,
                              onPressed:(){setState(()=>bookingStarted=true);unawaited(snapPhone(middle));}),
                            if(bounds.maxHeight>=760)...[
                              const SizedBox(height:6),
                              Row(children:[
                                Expanded(child:WsRiderTextButton.icon(
                                  onPressed:()=>selectService('send'),icon:const Icon(Icons.local_shipping_outlined),label:const Text('Send parcel'))),
                                const SizedBox(width:6),
                                Expanded(child:WsRiderTextButton.icon(
                                  onPressed:()=>selectService('food'),icon:const Icon(Icons.restaurant_menu),label:const Text('Food & market'))),
                              ]),
                            ],
                          ]),
                        )
                        else if(compact)WsSwitcher(switchKey:bookingStarted?'resume':'new',kind:WsSwitchKind.axisY,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
                          Row(children:[
                            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                              Text(bookingStarted?'RIDE / PLAN':'NEW RIDE',style:WsType.labelSmall.copyWith(color:ws.contentAccent,fontWeight:FontWeight.w800,letterSpacing:1)),
                              Text(bookingStarted?(to?.address??'Continue your ride'):'Where to?',maxLines:1,overflow:TextOverflow.ellipsis,style:WsType.headingSmall.copyWith(color:ws.contentPrimary,fontWeight:FontWeight.w800)),
                            ])),
                            WsRiderIconButton(tooltip:'Expand ride controls',icon:const Icon(Icons.keyboard_arrow_up_rounded),onPressed:(){setState(()=>bookingStarted=true);unawaited(snapPhone(middle));}),
                          ]),
                          if(!visibleFare)WsButton(label:bookingStarted?'Continue booking':'New ride',kind:WsButtonKind.accent,fullWidth:true,leadingIcon:Icons.route_rounded,
                            onPressed:(){setState(()=>bookingStarted=true);unawaited(snapPhone(middle));}),
                        ]))
                        else...[
                          if(mapboxConfigured&&exposedRoute.isNotEmpty&&!schematic)Text('Directions powered by Mapbox',style:WsType.labelSmall.copyWith(color:ws.contentSecondary)),
                          if(mapboxSelected&&!mapboxConfigured)const StatusBanner(message:'Mapbox selected without a valid public token. Using local demo map and locations.'),
                          ...plannerControls(compact:true,stickyCta:true),
                        ],
                      ],
                    )),
                    AnimatedSize(
                      duration:expansionMotion.isReduced?Duration.zero:expansionMotion.duration,curve:expansionMotion.curve,alignment:Alignment.bottomCenter,
                      child:WsSwitcher(
                        switchKey:visibleFare?'quote-ready':'no-quote',kind:WsSwitchKind.axisY,
                        child:visibleFare?Container(
                          decoration:BoxDecoration(color:ws.backgroundTertiary,border:Border(top:BorderSide(color:ws.borderOpaque))),
                          padding:EdgeInsets.fromLTRB(WsSpace.s400,WsSpace.s200,WsSpace.s400,bottomInset+WsSpace.s200),
                          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
                            Row(children:[
                              Expanded(child:Text('Estimated fare',style:WsType.labelMedium.copyWith(color:ws.contentSecondary))),
                              const SizedBox(width:8),
                              WsNumberTicker(money(fare.fareCents,fare.currency),style:WsType.headingSmall.copyWith(color:ws.contentAccent,fontWeight:FontWeight.w800),liveRegion:true),
                            ]),
                            const SizedBox(height:WsSpace.s100),
                            WsButton(kind:WsButtonKind.accent,label:'Request ${typeTitle(selected)}',fullWidth:true,onPressed:c.busy?null:confirmRide),
                          ]),
                        ):const SizedBox.shrink(),
                      ),
                    ),
                  ]),
                );
              },
            ),
          ),
          // Compact top chrome floats over the real streets, not in an AppBar.
          Positioned(
            top:safe.top+WsSpace.s100,left:WsSpace.s300,right:WsSpace.s300,
            child:Column(mainAxisSize:MainAxisSize.min,children:[
              WsRideMapGlass(
                padding:const EdgeInsets.symmetric(horizontal:WsSpace.s200,vertical:WsSpace.s100),
                child:Column(mainAxisSize:MainAxisSize.min,children:[
                  Padding(
                    padding:const EdgeInsets.fromLTRB(8,4,2,6),
                    child:Row(children:[
                      Container(width:36,height:36,decoration:BoxDecoration(color:ws.accent,borderRadius:BorderRadius.circular(12)),
                        child:Icon(Icons.route_rounded,size:22,color:ws.contentOnAccent)),
                      const SizedBox(width:10),
                      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        Text('WALL STREET',style:WsType.labelSmall.copyWith(color:ws.contentSecondary,letterSpacing:1.6,fontWeight:FontWeight.w700)),
                        Text('Rides',style:WsType.headingSmall.copyWith(color:ws.contentPrimary,fontWeight:FontWeight.w800)),
                      ])),
                      if(widget.onToggleTheme!=null)
                        WsRiderIconButton(
                          tooltip:Theme.of(context).brightness==Brightness.light?'Switch to night theme':'Switch to day theme',
                          icon:Icon(Theme.of(context).brightness==Brightness.light?Icons.dark_mode_outlined:Icons.light_mode_outlined),
                          onPressed:widget.onToggleTheme),
                      WsRiderIconButton(tooltip:'Open account',icon:const Icon(Icons.person_outline),onPressed:()=>selectService('account')),
                      WsRiderIconButton(
                        tooltip:servicesOpen?'Close services':'Open services, $serviceCount unread notifications',
                        icon:WsRiderBadge(label:Text(serviceCount>99?'99+':'$serviceCount'),isLabelVisible:serviceCount>0,child:Icon(servicesOpen?Icons.close_rounded:Icons.apps_rounded)),
                        onPressed:toggleServices,
                      ),
                    ]),
                  ),
                  ValueListenableBuilder<double>(
                    valueListenable:phoneSheetExtent,
                    builder:(context,extent,_) {
                      if(!active&&extent>.38)return const SizedBox.shrink();
                      return Column(mainAxisSize:MainAxisSize.min,children:[
                        Container(height:1,color:ws.borderOpaque),
                        Padding(
                          padding:const EdgeInsets.symmetric(horizontal:8,vertical:2),
                          child:active?WsSwitcher(switchKey:current.status,kind:WsSwitchKind.fadeThrough,child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
                    Text(current.status=='requested'?'NEW RIDE':'YOUR RIDE',style:WsType.labelSmall.copyWith(color:ws.contentAccent,fontWeight:FontWeight.w700)),
                    Text(statusTitle(current.status),maxLines:2,overflow:TextOverflow.ellipsis,style:WsType.headingSmall.copyWith(color:ws.contentPrimary,fontWeight:FontWeight.w800)),
                  ])):Column(mainAxisSize:MainAxisSize.min,children:[
                    WsRideMapSearchAction(icon:Icons.radio_button_checked,label:from?.address??'Pickup location',onPressed:()=>openPhonePlace(true)),
                    WsRideMapSearchAction(icon:Icons.search_rounded,label:to?.address??'Where to?',primary:true,onPressed:()=>openPhonePlace(false)),
                  ])),
                      ]);
                    },
                  ),
                ]),
              ),
              const SizedBox(height:WsSpace.s200),
              WsSwitcher(switchKey:servicesOpen,kind:WsSwitchKind.axisY,child:servicesOpen?WsRideServiceLauncher(actions:[
                WsRideServiceAction(label:'Ride',icon:Icons.directions_car_outlined,onPressed:()=>selectService('ride')),
                WsRideServiceAction(label:'Send / Courier',icon:Icons.local_shipping_outlined,onPressed:()=>selectService('send')),
                WsRideServiceAction(label:'Food & market',icon:Icons.restaurant_menu,onPressed:()=>selectService('food')),
                WsRideServiceAction(label:'Business',icon:Icons.business_center_outlined,onPressed:()=>selectService('business')),
                WsRideServiceAction(label:'Trips',icon:Icons.receipt_long_outlined,onPressed:()=>selectService('trips')),
                WsRideServiceAction(label:'Wallet',icon:Icons.wallet_outlined,onPressed:()=>selectService('wallet')),
                WsRideServiceAction(label:'Inbox',icon:Icons.notifications_outlined,onPressed:()=>selectService('inbox')),
                WsRideServiceAction(label:'Account',icon:Icons.person_outline,onPressed:()=>selectService('account')),
              ]):const SizedBox.shrink()),
            ]),
          ),
        ]);
      }
      if(current!=null)return ActiveRideScreen(controller:c,ride:current);
      // Landscape, tablet and keyboard-constrained windows remain fully
      // scrollable so fixed map/sheet panels cannot overflow.
      return contentWidth(ListView(
        padding:const EdgeInsets.fromLTRB(WsSpace.s400,WsSpace.s200,WsSpace.s400,WsSpace.s600),
        keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
        children:[
          header(),const SizedBox(height:WsSpace.s400),mapPanel(290),
          const SizedBox(height:WsSpace.s400),...plannerControls(),
        ],
      ));
    });
  }
}

class PlaceSearchSheet extends StatefulWidget {
  const PlaceSearchSheet({super.key,required this.geo,required this.title,this.initial,this.savedPlaces=const []});
  final RideGeoService geo;
  final String title;
  final Place? initial;
  final List<Json> savedPlaces;
  @override
  State<PlaceSearchSheet> createState()=>_PlaceSearchSheetState();
}
class _PlaceSearchSheetState extends State<PlaceSearchSheet>{
  final search=TextEditingController(), address=TextEditingController(), lat=TextEditingController(),lng=TextEditingController();
  List<PlaceResult> results=[];
  bool busy=false;
  String? error;
  Timer? debounce;
  int sequence=0;
  @override
  void initState(){super.initState();if(widget.initial!=null){address.text=widget.initial!.address;lat.text=widget.initial!.lat.toString();lng.text=widget.initial!.lng.toString();}query('');}
  Future<void> query(String value)async{
    final id=++sequence;
    setState((){busy=true;error=null;});
    try{
      final res=await widget.geo.search(value);
      if(mounted&&id==sequence)setState(()=>results=res);
    }catch(e){if(mounted&&id==sequence)setState(()=>error='Address search unavailable. Enter coordinates manually.');}
    finally{if(mounted&&id==sequence)setState(()=>busy=false);}
  }
  void manual(){
    final a=double.tryParse(lat.text.trim()),b=double.tryParse(lng.text.trim());
    if(address.text.trim().isEmpty||a==null||b==null||!a.isFinite||!b.isFinite||a.abs()>90||b.abs()>180){setState(()=>error='Enter an address and valid latitude/longitude.');return;}
    Navigator.pop(context,Place(address.text.trim(),a,b));
  }
  @override
  Widget build(BuildContext context)=>Padding(
    padding:EdgeInsets.only(bottom:MediaQuery.viewInsetsOf(context).bottom),
    child: SizedBox(height:MediaQuery.sizeOf(context).height*.78,
      child:ListView(keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,padding:const EdgeInsets.fromLTRB(WsSpace.s500,WsSpace.s400,WsSpace.s500,WsSpace.s600),children:[
        Row(children:[Expanded(child:Text(widget.title,style:Theme.of(context).textTheme.headlineSmall)),WsRiderIconButton(onPressed:()=>Navigator.pop(context),tooltip:'Close',icon:const Icon(Icons.close))]),
        const SizedBox(height:14),
        WsRiderTextField(controller:search,autofocus:true,decoration:InputDecoration(labelText:demoGeo?'Search demo locations':'Search locations',prefixIcon:const Icon(Icons.search)),onChanged:(v){debounce?.cancel();debounce=Timer(const Duration(milliseconds:300),()=>query(v));}),
        if(busy)const WsRiderLinearProgress(),
        const SizedBox(height:10),
        if(search.text.isEmpty&&widget.savedPlaces.isNotEmpty)...[
          Text('Saved places',style:Theme.of(context).textTheme.titleMedium),
          for(final saved in widget.savedPlaces)WsRiderListTile(leading:const Icon(Icons.bookmark_outline),title:Text((saved['label']??saved['address']).toString()),subtitle:Text((saved['address']??'').toString()),onTap:()=>Navigator.pop(context,Place.fromJson(saved))),
          const WsRiderDivider(),
        ],
        if(mapboxConfigured&&results.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:WsSpace.s200),child:MapboxAttribution(searchOnly:true)),
        if(results.any((p)=>!p.storageAllowed))const StatusBanner(message:'Some search results are temporary and cannot be used for a booking or saved place. Select a permitted saved result or independently enter coordinates or use a map pin.'),
        for(final p in results)WsRiderListTile(
          enabled:p.storageAllowed,
          leading:const Icon(Icons.location_on_outlined),
          title:Text(p.name),
          subtitle:Text(p.storageAllowed?p.address:'${p.address}\nTemporary result · cannot use for booking'),
          onTap:p.storageAllowed?()=>Navigator.pop(context,Place(p.address,p.point.latitude,p.point.longitude)):null,
        ),
        if(!busy&&results.isEmpty)WsRiderListTile(title:Text(demoGeo?'No matching demo locations':'No matching locations'),subtitle:const Text('Use a map pin or enter coordinates below.')),
        const WsRiderDivider(height:30),
        Text('Set a precise location',style:Theme.of(context).textTheme.titleMedium),
        const SizedBox(height:10),
        WsRiderTextField(controller:address,decoration:const InputDecoration(labelText:'Location label')),
        const SizedBox(height:10),
        Row(children:[
          Expanded(child:WsRiderTextField(controller:lat,keyboardType:const TextInputType.numberWithOptions(decimal:true,signed:true),decoration:const InputDecoration(labelText:'Latitude'))),
          const SizedBox(width:12),
          Expanded(child:WsRiderTextField(controller:lng,keyboardType:const TextInputType.numberWithOptions(decimal:true,signed:true),decoration:const InputDecoration(labelText:'Longitude'))),
        ]),
        if(error!=null)Padding(padding:const EdgeInsets.symmetric(vertical:10),child:StatusBanner(message:error!,error:true)),
        const SizedBox(height:16),
        WsButton(kind:WsButtonKind.primary,label:'Use coordinates',onPressed:manual,fullWidth:true),
      ]),
    ),
  );
  @override
  void dispose(){debounce?.cancel();search.dispose();address.dispose();lat.dispose();lng.dispose();super.dispose();}
}

class ActiveRideScreen extends StatelessWidget{
  const ActiveRideScreen({super.key,required this.controller,required this.ride,this.detailsOnly=false});
  final RiderController controller;
  final Ride ride;
  final bool detailsOnly;

  @override
  Widget build(BuildContext context){
    final theme=Theme.of(context), c=controller;
    final loc=ride.driverLocation;
    final hasDriverLocation=loc.containsKey('lat')&&loc.containsKey('lng')||loc.containsKey('latitude')&&loc.containsKey('longitude');
    final driverPoint=hasDriverLocation?GeoPoint(asDouble(loc['lat']??loc['latitude']),asDouble(loc['lng']??loc['longitude'])):null;
    final markers=[
      RideMarker(id:'pickup',point:point(ride.pickup),label:ride.pickup.address,kind:RideMarkerKind.pickup),
      RideMarker(id:'dropoff',point:point(ride.dropoff),label:ride.dropoff.address,kind:RideMarkerKind.dropoff),
      if(driverPoint!=null) RideMarker(id:'driver',point:driverPoint,label:'Driver last reported position',kind:RideMarkerKind.driver),
    ];
    return contentWidth(ListView(padding:const EdgeInsets.fromLTRB(16,12,16,24),children:[
      WsSwitcher(switchKey:ride.status,kind:WsSwitchKind.fadeThrough,child:WsRiderSectionHeader(
        eyebrow:'Ride / tracking',
        title:statusTitle(ride.status),
        subtitle:ride.status=='requested'?'Your request is sent to available drivers.':ride.status=='cancelled'?'This trip was cancelled.':ride.status=='completed'?'Thanks for riding with us.':'Trip status updates every five seconds while active.',
        trailing:WsBadge(label:ride.active?'ACTIVE':'ENDED',tone:ride.active?WsTone.accent:WsTone.neutral),
      )),
      const SizedBox(height:18),
      WsRiderMapHero(statusLabel:'TRIP TRACKING',child:SizedBox(height:MediaQuery.sizeOf(context).width<600?260:340,child:RideMap(markers:markers,route:[point(ride.pickup),point(ride.dropoff)],simulatedRoute:true,tileConfig:configuredTiles,center:driverPoint??point(ride.pickup)))),
      const SizedBox(height:6),
      Text('Location preview • route is schematic, not turn-by-turn navigation.',style:theme.textTheme.bodySmall),
      if(ride.active)...[
        const SizedBox(height:WsSpace.s200),
        Wrap(spacing:WsSpace.s200,runSpacing:WsSpace.s200,children:[
          WsRiderOutlinedButton.icon(onPressed:()=>showSafety(context,c,ride),icon:const Icon(Icons.shield_outlined),label:const Text('Trip safety')),
          if(ride.driverId.isNotEmpty)WsRiderOutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>TripChatScreen(controller:c,ride:ride))),icon:const Icon(Icons.chat_bubble_outline),label:const Text('Message your driver')),
        ]),
      ],
      const SizedBox(height:WsSpace.s300),
      if(ride.status!='cancelled')TripTimeline(ride:ride),
      WsRiderCard(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        WsRiderListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.radio_button_checked),title:Text(ride.pickup.address),subtitle:const Text('Pickup')),
        const WsRiderDivider(),
        WsRiderListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.location_on_outlined),title:Text(ride.dropoff.address),subtitle:const Text('Destination')),
        const WsRiderDivider(),
        Row(children:[Icon(typeIcon(ride.vehicleType)),const SizedBox(width:12),Expanded(child:Text(typeTitle(ride.vehicleType))),Text(money(ride.fare.fareCents,ride.fare.currency),style:theme.textTheme.titleLarge)]),
        const SizedBox(height:12),
        if(ride.driverId.isNotEmpty)...[
          Text('Assigned driver · ${ride.data['driver_name']??ride.driverId}',style:theme.textTheme.titleMedium),
          if(ride.data['vehicle'] is Map) Text('${asJson(ride.data['vehicle'])['color']??''} ${asJson(ride.data['vehicle'])['make']??''} ${asJson(ride.data['vehicle'])['model']??''} • plate ${asJson(ride.data['vehicle'])['plate']??'Unavailable'}'),
          Text(hasDriverLocation?'Last reported driver position · ${noticeDate(context,DateTime.tryParse((loc['updated_at']??'').toString()))}':'Awaiting driver location update.'),
        ]else const Text('No driver assigned yet.'),
      ]))),
      const SizedBox(height:12),
      PaymentPanel(controller:c,ride:ride),
      const SizedBox(height:12),
      if(ride.status=='completed')...[
        if(!c.ratedIds.contains(ride.id)&&ride.data['rating']==null)WsRiderOutlinedButton.icon(onPressed:c.busy?null:()=>showRating(context,c,ride),icon:const Icon(Icons.star_border),label:const Text('Rate your driver')),
        const SizedBox(height:10),
        WsButton(kind:WsButtonKind.primary,label:'Book another ride',onPressed:detailsOnly?()=>Navigator.pop(context):c.dismissCurrent,fullWidth:true),
      ]else if(ride.status=='cancelled')WsButton(kind:WsButtonKind.primary,label:'Book another ride',onPressed:detailsOnly?()=>Navigator.pop(context):c.dismissCurrent,fullWidth:true)
      else...[
        if(ride.status!='in_progress')WsRiderTextButton.icon(onPressed:c.busy?null:()=>showCancel(context,c,ride),icon:const Icon(Icons.cancel_outlined),label:const Text('Cancel ride')),
      ],
    ]));
  }
}

class TripTimeline extends StatelessWidget{
  const TripTimeline({super.key,required this.ride});
  final Ride ride;
  @override
  Widget build(BuildContext context){
    const labels=['Requested','Driver matched','Arrived','On trip','Complete'];
    const keys=['requested','accepted','arrived','in_progress','completed'];
    final stage=keys.indexOf(ride.status),ws=context.ws;
    return WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('TRIP PROGRESS',style:WsType.labelSmall.copyWith(color:ws.contentSecondary)),
      const SizedBox(height:WsSpace.s200),
      WsSwitcher(switchKey:ride.status,kind:WsSwitchKind.axisY,child:Wrap(spacing:WsSpace.s200,runSpacing:WsSpace.s200,children:[
        for(var i=0;i<labels.length;i++)WsBadge(label:labels[i],tone:i==stage?WsTone.accent:i<stage?WsTone.positive:WsTone.neutral,
          icon:i<stage?Icons.check_rounded:i==stage?Icons.radio_button_checked:null),
      ])),
    ]));
  }
}

class PaymentPanel extends StatelessWidget{
  const PaymentPanel({super.key,required this.controller,required this.ride});
  final RiderController controller;
  final Ride ride;
  @override
  Widget build(BuildContext context){
    final c=controller,intent=c.paymentFor(ride.id);
    final captured=intent?.status=='captured'||intent?.status=='refunded'||intent?.status=='partially_refunded';
    return WsRiderCard(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Wrap(spacing:9,runSpacing:4,crossAxisAlignment:WrapCrossAlignment.center,children:[const Icon(Icons.credit_card_outlined),Text('Payment',style:Theme.of(context).textTheme.titleLarge),const WsRiderChip(label:Text('TEST'))]),
      const SizedBox(height:6),
      Text(intent==null?'No authorized test payment.':'${money(intent.cents,intent.currency)} • ${intent.status.replaceAll('_',' ')}'),
      if(c.paymentWarning!=null)Padding(padding:const EdgeInsets.only(top:8),child:StatusBanner(message:c.paymentWarning!,error:true)),
      if(intent==null&&ride.status!='cancelled')WsRiderTextButton(onPressed:c.busy?null:()=>c.authorize(ride),child:const Text('Authorize test payment')),
      if(intent!=null&&ride.status=='completed'&&intent.status=='authorized')WsRiderFilledButton.icon(onPressed:c.busy?null:()=>c.capture(intent),icon:const Icon(Icons.confirmation_number_outlined),label:const Text('Complete test payment')),
      if(intent!=null&&captured)WsRiderTextButton.icon(onPressed:()=>showReceipt(context,c,intent),icon:const Icon(Icons.receipt_long_outlined),label:const Text('View receipt')),
    ])));
  }
}

Future<void> showCancel(BuildContext context,RiderController controller,Ride ride)async{
  final reason=TextEditingController();
  final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Cancel this ride?'),content:WsRiderTextField(controller:reason,maxLines:2,decoration:const InputDecoration(labelText:'Reason (optional)')),actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Keep ride')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Cancel ride'))]));
  final value=reason.text.trim();reason.dispose();
  if(confirmed==true)await controller.cancel(ride,value);
}
Future<void> showRating(BuildContext context,RiderController c,Ride ride)async{
  final comment=TextEditingController();
  var stars=5;
  final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setLocal)=>WsRiderDialog(
    title:const Text('How was your ride?'),
    content:Column(mainAxisSize:MainAxisSize.min,children:[
      Wrap(alignment:WrapAlignment.center,children:List.generate(5,(i)=>WsRiderIconButton(tooltip:'${i+1} stars',onPressed:()=>setLocal(()=>stars=i+1),icon:Icon(i<stars?Icons.star:Icons.star_border,color:ctx.ws.contentAccent)))),
      Text('$stars out of 5'),
      WsRiderTextField(controller:comment,maxLines:3,maxLength:500,decoration:const InputDecoration(labelText:'Comments (optional)')),
    ]),
    actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Not now')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Submit rating'))],
  )));
  final value=comment.text.trim();comment.dispose();
  if(confirmed==true){
    final success=await c.rate(ride,stars,value);
    if(success&&context.mounted)showWsRiderToast(context,'Thank you for your rating.');
  }
}
Future<void> showReceipt(BuildContext context,RiderController c,PaymentIntent intent)async{
  await showDialog(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Ride receipt'),content:FutureBuilder<Json>(
    future:c.api.receipt(intent.id),
    builder:(context,snapshot){
      if(snapshot.connectionState!=ConnectionState.done)return const SizedBox(height:72,child:Center(child:WsRiderCircularProgress()));
      if(snapshot.hasError)return Text(snapshot.error.toString());
      final receipt=snapshot.data??{};
      return SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
        if(receipt['is_test']==true||intent.isTest)const StatusBanner(message:'Test receipt. No real payment occurred.'),
        const SizedBox(height:12),
        for(final entry in {'Receipt':receipt['receipt_id'],'Trip':receipt['ride_id'],'Status':receipt['status'],'Charged':money(asInt(receipt['charged_cents']),intent.currency),'Refunded':money(asInt(receipt['refunded_cents']),intent.currency),'Net':money(asInt(receipt['net_cents']),intent.currency),'Date':receipt['updated_at']??receipt['created_at']}.entries)
          if(entry.value!=null)Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text('${entry.key}: ${entry.value}')),
      ]));
    },
  ),actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))]));
}

Future<void> showSafety(BuildContext context,RiderController c,Ride ride)async{
  await showDialog(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Ride safety'),content:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
    const Text('Confirm the driver and vehicle before entering the car. If you are in immediate danger, contact local emergency services directly.'),
    const SizedBox(height:12),
    Text('Trip reference: ${ride.id}'),
    Text('Pickup: ${ride.pickup.address}'),
    Text('Destination: ${ride.dropoff.address}'),
    const SizedBox(height:12),
    const StatusBanner(message:'This app does not contact emergency services or share your trip automatically.'),
  ])),actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close')),WsRiderFilledButton(onPressed:(){Navigator.pop(ctx);showSafetyReport(context,c,ride);},child:const Text('Report concern'))]));
}

class HistoryScreen extends StatelessWidget{
  const HistoryScreen({super.key,required this.controller});
  final RiderController controller;
  @override
  Widget build(BuildContext context)=>contentWidth(WsRiderRefresh(onRefresh:()=>controller.refresh(),child:ListView(
    padding:const EdgeInsets.fromLTRB(16,8,16,30),children:[
      const WsRiderSectionHeader(eyebrow:'Rider / activity',title:'Your trips',subtitle:'Trip activity, ride details and receipts.'),
      const SizedBox(height:20),
      if(controller.rides.isEmpty)const EmptyPanel(icon:Icons.history,title:'No trips yet',subtitle:'Trips will appear here once you request your first ride.'),
      for(final ride in controller.rides)WsRiderCard(child:WsRiderListTile(
        leading:WsRiderAvatar(child:Icon(typeIcon(ride.vehicleType))),
        title:Text(ride.dropoff.address,maxLines:2,overflow:TextOverflow.ellipsis),
        subtitle:Text('${ride.status.replaceAll('_',' ')} • ${displayDate(ride.createdAt)}\nFrom ${ride.pickup.address}',maxLines:3),
        trailing:Column(mainAxisAlignment:MainAxisAlignment.center,children:[Text(money(ride.fare.fareCents,ride.fare.currency)),const Icon(Icons.chevron_right)]),
        onTap:()=>Navigator.of(context).push(MaterialPageRoute(builder:(ctx)=>Scaffold(appBar:WsRiderAppBar(title:const Text('Trip details')),body:ListenableBuilder(listenable:controller,builder:(context,_){final matches=controller.rides.where((r)=>r.id==ride.id).toList();return ActiveRideScreen(controller:controller,ride:matches.isEmpty?ride:matches.first,detailsOnly:true);}))))
      )),
    ],
  )));
}
String displayDate(String raw){final date=DateTime.tryParse(raw)?.toLocal();if(date==null)return raw;return '${date.year}-${date.month.toString().padLeft(2,'0')}-${date.day.toString().padLeft(2,'0')}';}

class EmptyPanel extends StatelessWidget{
  const EmptyPanel({super.key,required this.icon,required this.title,required this.subtitle});
  final IconData icon;
  final String title,subtitle;
  @override
  Widget build(BuildContext context)=>WsRiderCard(child:WsEmptyState(icon:icon,title:title,message:subtitle));
}

class PaymentsScreen extends StatelessWidget{
  const PaymentsScreen({super.key,required this.controller});
  final RiderController controller;
  @override
  Widget build(BuildContext context)=>contentWidth(WsRiderRefresh(onRefresh:()=>controller.refresh(),child:ListView(
    padding:const EdgeInsets.fromLTRB(16,8,16,30),children:[
      const WsRiderSectionHeader(eyebrow:'Rider / payments',title:'Wallet',subtitle:'Payment methods and ride receipts.',trailing:WsBadge(label:'TEST',tone:WsTone.warning)),
      const SizedBox(height:16),
      WsRiderCard(child:WsRiderListTile(leading:const Icon(Icons.credit_card_outlined),title:const Text('Local test payment'),subtitle:const Text('No card details stored. No real funds collected.'),trailing:const WsRiderChip(label:Text('TEST')))),
      const SizedBox(height:12),
      if(controller.paymentWarning!=null)StatusBanner(message:controller.paymentWarning!,error:true),
      const SizedBox(height:16),
      Text('Transactions',style:Theme.of(context).textTheme.titleLarge),
      if(controller.payments.isEmpty)const EmptyPanel(icon:Icons.wallet_outlined,title:'No payments yet',subtitle:'Test authorizations and receipts will appear here.'),
      for(final pay in controller.payments)WsRiderCard(child:WsRiderListTile(leading:const Icon(Icons.receipt_long_outlined),title:Text(money(pay.cents,pay.currency)),subtitle:Text('Ride ${pay.rideId} • ${pay.status.replaceAll('_',' ')}'),trailing:const Icon(Icons.chevron_right),onTap:()=>showReceipt(context,controller,pay))),
    ],
  )));
}

class AccountScreen extends StatelessWidget{
  const AccountScreen({super.key,required this.controller,required this.darkMode,required this.onToggleTheme});
  final RiderController controller;
  final bool darkMode;
  final VoidCallback onToggleTheme;
  @override
  Widget build(BuildContext context){
    final user=controller.user??{};
    return contentWidth(ListView(padding:const EdgeInsets.fromLTRB(16,8,16,30),children:[
      const WsRiderSectionHeader(eyebrow:'Rider / profile',title:'Account',subtitle:'Manage your identity, preferences and support.'),
      const SizedBox(height:16),
      WsRiderCard(child:Padding(padding:const EdgeInsets.all(20),child:Row(children:[
        WsRiderAvatar(radius:30,child:Text((user['name']??'R').toString().isEmpty?'R':(user['name']??'R').toString()[0].toUpperCase(),style:Theme.of(context).textTheme.headlineMedium)),
        const SizedBox(width:16),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text((user['name']??'Rider').toString(),style:Theme.of(context).textTheme.titleLarge),
          Text((user['email']??'').toString()),
          if(user['phone']!=null&&user['phone'].toString().isNotEmpty)Text(user['phone'].toString()),
        ])),
      ]))),
      const SizedBox(height:12),
      WsRiderListTile(leading:const Icon(Icons.edit_outlined),title:const Text('Edit profile'),trailing:const Icon(Icons.chevron_right),onTap:()=>showEditProfile(context,controller)),
      WsRiderListTile(leading:const Icon(Icons.bookmark_outline),title:const Text('Saved places'),subtitle:Text('${controller.savedPlaces.length} saved'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>SavedPlacesScreen(controller:controller)))),
      WsRiderListTile(leading:const Icon(Icons.support_agent),title:const Text('Help & support'),subtitle:const Text('Trip, payment or account assistance'),trailing:const Icon(Icons.chevron_right),onTap:()=>showSupport(context,controller)),
      WsRiderListTile(leading:const Icon(Icons.assignment_outlined),title:const Text('My support requests'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>SupportTicketsScreen(controller:controller)))),
      WsRiderListTile(leading:const Icon(Icons.shield_outlined),title:const Text('Safety & privacy'),trailing:const Icon(Icons.chevron_right),onTap:()=>showDialog(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Safety & privacy'),content:const Text('Your pickup, destination and trip history are associated with your account. Driver location is displayed only for the applicable ride. Test maps do not provide live navigation. In an emergency, contact local emergency services directly.'),actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))]))),
      WsRiderListTile(leading:Icon(darkMode?Icons.dark_mode_outlined:Icons.light_mode_outlined),title:const Text('Appearance'),subtitle:Text(darkMode?'Dark mode':'Light mode'),trailing:WsBadge(label:darkMode?'DARK':'LIGHT',tone:WsTone.neutral),onTap:onToggleTheme),
      WsRiderListTile(leading:const Icon(Icons.settings_outlined),title:const Text('Connection'),subtitle:Text(controller.api.baseUrl),onTap:()=>showDialog(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Server configuration'),content:Text('Current API: ${controller.api.baseUrl}\n\nChange with --dart-define=RIDE_API_BASE=<full API URL>. Use HTTPS outside local development.'),actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))]))),
      const WsRiderDivider(),
      WsRiderListTile(leading:const Icon(Icons.logout),title:const Text('Sign out'),onTap:controller.busy?null:()async{final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Sign out?'),content:const Text('Your ride history remains saved on the server.'),actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Stay signed in')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Sign out'))]));if(yes==true)controller.signOut();}),
    ]));
  }
}
Future<void> showSupport(BuildContext context,RiderController controller)async{
  final text=TextEditingController();
  String category='trip';
  final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setLocal)=>WsRiderDialog(title:const Text('Contact support'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    WsSelect<String>(value:category,label:'Issue type',options:const [WsSelectOption(value:'trip',label:'Trip issue'),WsSelectOption(value:'payment',label:'Payment'),WsSelectOption(value:'general',label:'Account/general'),WsSelectOption(value:'safety',label:'Safety concern')],onChanged:(v)=>setLocal(()=>category=v)),
    const SizedBox(height:14),
    WsRiderTextField(controller:text,maxLines:4,maxLength:1000,decoration:const InputDecoration(labelText:'Describe the issue')),
    const Text('For immediate danger, contact local emergency services.'),
  ])),actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Submit'))])));
  final value=text.text.trim();text.dispose();
  if(confirmed==true&&context.mounted){
    if(value.length<5){showWsRiderToast(context,'Please enter more details.');return;}
    final success=await controller.support(category,'Rider support: $category',value,rideId:controller.current?.id);
    if(success&&context.mounted)showWsRiderToast(context,'Support ticket submitted.');
  }
}
