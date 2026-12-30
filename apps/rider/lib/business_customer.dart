part of 'main.dart';

/// The business portal has an independent scoped state model. Consumer
/// wallet/payment endpoints are never used for organization trip billing.
class BusinessPortalState extends ChangeNotifier {
  final RiderController rider;
  BusinessPortalState(this.rider);
  Json overview={};
  List<Json> members=[], trips=[];
  String? nextCursor,error;
  bool busy=false,loading=false,disposed=false;
  String get currency=>(asJson(overview['organization'])['currency']??'USD').toString();
  bool get manager=>overview['is_manager']==true;
  Json get organization=>asJson(overview['organization']);
  Json get membership=>asJson(overview['membership']);
  Json get spend=>asJson(overview['spend']);
  void emit(){if(!disposed)notifyListeners();}
  Future<void> refresh({bool append=false})async{
    if(loading||disposed||rider.user==null||append&&nextCursor==null)return;
    loading=true;emit();
    try{
      final cursor=append?nextCursor:null;
      final tripPath=Uri(path:'/business/rides',queryParameters:{'limit':'100',if(cursor!=null)'before_id':cursor}).toString();
      final result=await Future.wait([
        rider.api.request('GET','/business/organization'),
        rider.api.request('GET','/business/members'),
        rider.api.request('GET',tripPath),
      ]);
      if(disposed)return;
      overview=asJson(result[0]);
      members=rider.api.items(result[1],'members').map(asJson).toList();
      final page=asJson(result[2]);
      final fetched=rider.api.items(page,'items').map(asJson).toList();
      if(append){final indexed={for(final trip in trips)trip['id']:trip};for(final trip in fetched){indexed[trip['id']]=trip;}trips=indexed.values.toList();}
      else{trips=fetched;}
      nextCursor=page['next_before_id']?.toString();error=null;
    }catch(e){if(!disposed)error='Could not refresh business account. $e';}
    finally{if(!disposed){loading=false;emit();}}
  }
  Future<Json?> action(String method,String path,{Json? body})async{
    if(busy||disposed||rider.user==null)return null;
    busy=true;error=null;emit();
    try{
      final result=asJson(await rider.api.request(method,path,body:body));
      if(disposed)return null;
      await refresh();
      return result;
    }catch(e){if(!disposed)error=e.toString();return null;}
    finally{if(!disposed){busy=false;emit();}}
  }
  Future<void> cancel(String recordId)async{await action('POST','/business/rides/${Uri.encodeComponent(recordId)}/cancel',body:{'reason':'Cancelled in business portal'});}
  Future<Json?> updateMember(String id,Json values)=>action('PATCH','/business/members/${Uri.encodeComponent(id)}',body:values);
  Future<Json?> provision(Json data)=>action('POST','/business/members/provision',body:data);
  @override
  void dispose(){disposed=true;super.dispose();}
}

class BusinessShell extends StatefulWidget{
  final RiderController controller;
  final bool darkMode;
  final VoidCallback onToggleTheme;
  const BusinessShell({super.key,required this.controller,required this.darkMode,required this.onToggleTheme});
  @override
  State<BusinessShell> createState()=>_BusinessShellState();
}
class _BusinessShellState extends State<BusinessShell> with WidgetsBindingObserver{
  late final portal=BusinessPortalState(widget.controller);
  int index=0;
  bool foreground=true,phoneMenuOpen=false;
  Timer? timer;
  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)portal.refresh();});
    timer=Timer.periodic(const Duration(seconds:12),(_){
      if(mounted&&foreground&&(index==0||index==2))portal.refresh();
    });
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){foreground=state==AppLifecycleState.resumed;if(foreground)portal.refresh();}
  @override
  Widget build(BuildContext context){
    final c=widget.controller;
    final phone=MediaQuery.sizeOf(context).width<600;
    void choose(int value){setState((){index=value;phoneMenuOpen=false;});if(value!=3&&value!=4)portal.refresh();}
    final pages=<Widget>[
      BusinessOverview(portal:portal),
      BusinessBooking(portal:portal,onBooked:()=>setState(()=>index=2)),
      BusinessTrips(portal:portal),
      CustomerDeliveryScreen(controller:c,active:index==3,showFood:false),
      AccountScreen(controller:c,darkMode:widget.darkMode,onToggleTheme:widget.onToggleTheme),
    ];
    return Scaffold(
      appBar:WsRiderAppBar(title:Row(children:[const Icon(Icons.business_center_outlined),const SizedBox(width:WsSpace.s200),const Flexible(child:Text('Wall Street Business',overflow:TextOverflow.ellipsis))]),
        actions:[NotificationBell(controller:c),if(phone)WsRiderIconButton(tooltip:phoneMenuOpen?'Close business services':'Open business services',onPressed:()=>setState(()=>phoneMenuOpen=!phoneMenuOpen),icon:Icon(phoneMenuOpen?Icons.close_rounded:Icons.apps_rounded)),WsRiderIconButton(tooltip:'Refresh business workspace',onPressed:portal.loading?null:()=>portal.refresh(),icon:const Icon(Icons.refresh))]),
      body:SafeArea(child:Stack(fit:StackFit.expand,children:[
        WsRideMotionTabs(index:index,children:pages),
        if(phone)Positioned(top:WsSpace.s200,left:WsSpace.s300,right:WsSpace.s300,
          child:WsSwitcher(switchKey:phoneMenuOpen,kind:WsSwitchKind.axisY,child:phoneMenuOpen?WsRideServiceLauncher(title:'Business workspace',actions:[
            WsRideServiceAction(label:'Workspace',icon:Icons.business_outlined,onPressed:()=>choose(0)),
            WsRideServiceAction(label:'Book ride',icon:Icons.directions_car_outlined,onPressed:()=>choose(1)),
            WsRideServiceAction(label:'Trips',icon:Icons.receipt_long_outlined,onPressed:()=>choose(2)),
            WsRideServiceAction(label:'Send / Courier',icon:Icons.local_shipping_outlined,onPressed:()=>choose(3)),
            WsRideServiceAction(label:'Account',icon:Icons.person_outline,onPressed:()=>choose(4)),
            WsRideServiceAction(label:'Inbox',icon:Icons.notifications_outlined,onPressed:(){setState(()=>phoneMenuOpen=false);Navigator.push(context,MaterialPageRoute(builder:(_)=>NotificationInboxScreen(controller:c)));}),
          ]):const SizedBox.shrink()),
        ),
      ])),
      bottomNavigationBar:phone?null:WsBottomNavigation(
        index:index,onChanged:(value){setState(()=>index=value);if(value!=3&&value!=4)portal.refresh();},
        items:const [
          WsNavItem(icon:Icons.business_outlined,activeIcon:Icons.business,label:'Business'),
          WsNavItem(icon:Icons.directions_car_outlined,activeIcon:Icons.directions_car,label:'Book'),
          WsNavItem(icon:Icons.receipt_long_outlined,activeIcon:Icons.receipt_long,label:'Trips'),
          WsNavItem(icon:Icons.local_shipping_outlined,activeIcon:Icons.local_shipping,label:'Send'),
          WsNavItem(icon:Icons.person_outline,activeIcon:Icons.person,label:'Account'),
        ],
      ),
    );
  }
  @override
  void dispose(){timer?.cancel();WidgetsBinding.instance.removeObserver(this);portal.dispose();super.dispose();}
}

class BusinessOverview extends StatelessWidget{
  final BusinessPortalState portal;
  const BusinessOverview({super.key,required this.portal});
  @override
  Widget build(BuildContext context)=>ListenableBuilder(listenable:portal,builder:(context,_){
    final org=portal.organization,spend=portal.spend,ws=context.ws;
    return contentWidth(WsRiderRefresh(onRefresh:portal.refresh,child:ListView(
      physics:const AlwaysScrollableScrollPhysics(),
      padding:const EdgeInsets.fromLTRB(WsSpace.s400,WsSpace.s200,WsSpace.s400,WsSpace.s600),children:[
        WsRiderSectionHeader(eyebrow:'Wall Street / Business',title:(org['name']??'Business workspace').toString(),
          subtitle:portal.manager?'Organization mobility and spending oversight.':'Your organization-sponsored trips and remaining spend.',
          trailing:WsBadge(label:portal.manager?'MANAGER':'MEMBER',tone:WsTone.accent)),
        const SizedBox(height:WsSpace.s300),
        if(portal.loading)const WsRiderLinearProgress(semanticsLabel:'Loading business account'),
        if(portal.error!=null)StatusBanner(message:portal.error!,error:true),
        if(org.isNotEmpty)...[
          const StatusBanner(message:'Organization bookings use an internal test spending ledger. No real payment is processed.'),
          if(org['active']==false)const StatusBanner(message:'This organization is not accepting new bookings.',error:true),
          const SizedBox(height:WsSpace.s300),
          WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('AVAILABLE TO BOOK',style:WsType.labelSmall.copyWith(color:ws.contentSecondary)),
            const SizedBox(height:WsSpace.s100),
            Text(money(asInt(spend['bookable_remaining_cents']),portal.currency),style:WsType.headingMedium.copyWith(color:ws.contentAccent,fontWeight:FontWeight.w800)),
            Text('Current UTC month • ${spend['period']??''}',style:WsType.paragraphSmall.copyWith(color:ws.contentSecondary)),
            const WsRiderDivider(),
            _LedgerMetric(label:'Your reserved trips',cents:asInt(spend['member_reserved_cents']),currency:portal.currency),
            _LedgerMetric(label:'Your completed trip ledger',cents:asInt(spend['member_posted_cents']),currency:portal.currency),
            _LedgerMetric(label:'Your voided reservations',cents:asInt(spend['member_voided_cents']),currency:portal.currency),
            if(spend['member_monthly_limit_cents']!=null)
              _LedgerMetric(label:'Your monthly cap',cents:asInt(spend['member_monthly_limit_cents']),currency:portal.currency)
            else const Text('No separate personal cap; organization availability applies.'),
          ])),
          if(portal.manager)...[
            const SizedBox(height:WsSpace.s400),
            const WsRiderSectionHeader(eyebrow:'Organization / Finance',title:'Monthly travel ledger'),
            WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              _LedgerMetric(label:'Organization budget',cents:asInt(spend['organization_monthly_budget_cents']),currency:portal.currency),
              _LedgerMetric(label:'Reserved',cents:asInt(spend['organization_reserved_cents']),currency:portal.currency),
              _LedgerMetric(label:'Completed',cents:asInt(spend['organization_posted_cents']),currency:portal.currency),
              _LedgerMetric(label:'Remaining',cents:asInt(spend['organization_remaining_cents']),currency:portal.currency),
              const SizedBox(height:WsSpace.s200),
              WsProgressBar(value:asInt(spend['organization_monthly_budget_cents'])==0?0:
                (asInt(spend['organization_used_cents'])/asInt(spend['organization_monthly_budget_cents'])).clamp(0.0,1.0).toDouble(),label:'Budget usage'),
            ])),
            const SizedBox(height:WsSpace.s300),
            WsButton(label:'Manage team',kind:WsButtonKind.primary,fullWidth:true,leadingIcon:Icons.groups_outlined,onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>BusinessTeamPage(portal:portal)))),
          ],
          const SizedBox(height:WsSpace.s400),
          const WsRiderSectionHeader(eyebrow:'Trip / Activity',title:'Recent business trips'),
          if(portal.trips.isEmpty)const EmptyPanel(icon:Icons.receipt_long_outlined,title:'No business trips',subtitle:'Book a business ride from the Book tab.'),
          for(final record in portal.trips.take(3))BusinessTripCard(record:record,portal:portal),
        ],
      ],
    )));
  });
}

class _LedgerMetric extends StatelessWidget{
  final String label,currency;
  final int cents;
  const _LedgerMetric({required this.label,required this.cents,required this.currency});
  @override
  Widget build(BuildContext context)=>Padding(
    padding:const EdgeInsets.symmetric(vertical:WsSpace.s200),
    child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Expanded(child:Text(label,style:WsType.paragraphSmall.copyWith(color:context.ws.contentSecondary))),
      const SizedBox(width:WsSpace.s200),
      WsNumberTicker(money(cents,currency),style:WsType.labelMedium.copyWith(color:context.ws.contentPrimary,fontWeight:FontWeight.w700),liveRegion:false),
    ]),
  );
}

int? parseBusinessCap(String text){
  final value=text.trim();
  if(value.isEmpty)return null;
  if(!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value))throw const ApiException('Enter a non-negative amount with at most two decimals.');
  final parts=value.split('.');
  final cents=int.parse(parts.first)*100+(parts.length>1?int.parse(parts[1].padRight(2,'0')):0);
  if(cents>1000000000)throw const ApiException('Amount is too large.');
  return cents;
}

class BusinessTeamPage extends StatelessWidget{
  final BusinessPortalState portal;
  const BusinessTeamPage({super.key,required this.portal});
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:const WsRiderAppBar(title:Text('Business team')),body:ListenableBuilder(listenable:portal,builder:(context,_){
    if(!portal.manager)return const Center(child:Text('Manager access required.'));
    return contentWidth(WsRiderRefresh(onRefresh:portal.refresh,child:ListView(padding:const EdgeInsets.all(WsSpace.s400),children:[
      const WsRiderSectionHeader(eyebrow:'Organization / People',title:'Manage team',subtitle:'Provision employees, control their monthly internal spending caps and suspend access.'),
      if(portal.error!=null)StatusBanner(message:portal.error!,error:true),
      if(portal.busy||portal.loading)const WsRiderLinearProgress(),
      const SizedBox(height:WsSpace.s300),
      WsButton(label:'Provision employee',kind:WsButtonKind.primary,fullWidth:true,leadingIcon:Icons.person_add_alt_1,onPressed:portal.busy?null:()=>provisionEmployee(context,portal)),
      const SizedBox(height:WsSpace.s300),
      for(final m in portal.members)WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        WsRiderListTile(title:Text((m['name']??'Member').toString()),subtitle:Text((m['email']??'').toString()),
          trailing:WsBadge(label:m['active']==true?'ACTIVE':'SUSPENDED',tone:m['active']==true?WsTone.positive:WsTone.warning)),
        _LedgerMetric(label:'Used this month',cents:asInt(m['used_cents']),currency:portal.currency),
        Text('Cap: ${m['monthly_limit_cents']==null?'Organization limit':money(asInt(m['monthly_limit_cents']),portal.currency)}'),
        if(m['member_role']!='manager'||m['user_id']==portal.membership['user_id'])
          Wrap(spacing:WsSpace.s200,children:[
            WsRiderTextButton(onPressed:portal.busy?null:()=>editBusinessLimit(context,portal,m),child:const Text('Edit cap')),
            if(m['member_role']!='manager')WsRiderTextButton(onPressed:portal.busy?null:()=>toggleBusinessMember(context,portal,m),child:Text(m['active']==true?'Suspend':'Reactivate')),
          ]),
      ])),
      const SizedBox(height:WsSpace.s300),
      const StatusBanner(message:'Provisioning creates a local account; the app does not send invitations or credentials. Production requires secure onboarding and account recovery.'),
    ])));
  }));
}

Future<void> editBusinessLimit(BuildContext context,BusinessPortalState portal,Json member)async{
  final cap=TextEditingController(text:member['monthly_limit_cents']==null?'':(asInt(member['monthly_limit_cents'])/100).toStringAsFixed(2));
  int? result;
  String? validation;
  final yes=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setState)=>WsRiderDialog(
    title:const Text('Monthly employee spend cap'),
    content:Column(mainAxisSize:MainAxisSize.min,children:[
      Text('Currency: ${portal.currency}. Leave blank for the organization cap.'),
      const SizedBox(height:WsSpace.s200),
      WsRiderTextField(controller:cap,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:'Monthly cap',errorText:validation)),
    ]),
    actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
      WsRiderFilledButton(onPressed:(){try{result=parseBusinessCap(cap.text);Navigator.pop(ctx,true);}catch(e){setState(()=>validation=e.toString());}},child:const Text('Save cap'))],
  )));
  cap.dispose();
  if(yes==true)await portal.updateMember(member['user_id'].toString(),{'monthly_limit_cents':result});
}
Future<void> toggleBusinessMember(BuildContext context,BusinessPortalState portal,Json member)async{
  final active=member['active']!=true;
  final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(
    title:Text(active?'Reactivate employee?':'Suspend employee?'),
    content:const Text('This controls access to new business bookings. Existing trips remain recorded.'),
    actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(active?'Reactivate':'Suspend'))],
  ));
  if(yes==true)await portal.updateMember(member['user_id'].toString(),{'active':active});
}
Future<void> provisionEmployee(BuildContext context,BusinessPortalState portal)async{
  final name=TextEditingController(),email=TextEditingController(),password=TextEditingController(),phone=TextEditingController(),cap=TextEditingController();
  final form=GlobalKey<FormState>();
  Json? data;
  String? validation;
  final yes=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setState)=>WsRiderDialog(
    title:const Text('Provision employee account'),
    content:SingleChildScrollView(child:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,children:[
      WsRiderFormField(controller:name,decoration:const InputDecoration(labelText:'Employee name'),validator:(v)=>(v?.trim().isEmpty??true)?'Name required':null),
      const SizedBox(height:WsSpace.s300),
      WsRiderFormField(controller:email,keyboardType:TextInputType.emailAddress,decoration:const InputDecoration(labelText:'Employee email'),validator:(v)=>!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v?.trim()??'')?'Valid email required':null),
      const SizedBox(height:WsSpace.s300),
      WsRiderFormField(controller:password,obscureText:true,decoration:const InputDecoration(labelText:'Initial password (14+ characters)'),validator:(v)=>(v?.length??0)<14?'At least 14 characters required':null),
      const SizedBox(height:WsSpace.s300),
      WsRiderTextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'Phone (optional)')),
      const SizedBox(height:WsSpace.s300),
      WsRiderTextField(controller:cap,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:'Monthly cap ${portal.currency} (optional)',errorText:validation)),
      const SizedBox(height:WsSpace.s200),
      const StatusBanner(message:'An approved employee account and organization membership are created. No invitation or password is sent automatically.'),
    ]))),
    actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),WsRiderFilledButton(onPressed:(){
      if(!(form.currentState?.validate()??false))return;
      try{data={'name':name.text.trim(),'email':email.text.trim(),'password':password.text,'phone':phone.text.trim(),'role':'member','monthly_limit_cents':parseBusinessCap(cap.text)};Navigator.pop(ctx,true);}
      catch(e){setState(()=>validation=e.toString());}
    },child:const Text('Create employee'))],
  )));
  for(final t in [name,email,password,phone,cap]){t.dispose();}
  if(yes==true&&data!=null){
    final result=await portal.provision(data!);
    if(result!=null&&context.mounted)showWsRiderToast(context,'Employee account created. No invitation was sent.');
  }
}

class BusinessBooking extends StatefulWidget{
  final BusinessPortalState portal;
  final VoidCallback onBooked;
  const BusinessBooking({super.key,required this.portal,required this.onBooked});
  @override
  State<BusinessBooking> createState()=>_BusinessBookingState();
}
class _BusinessBookingState extends State<BusinessBooking>{
  Place? pickup,dropoff;
  String? memberId;
  String type='standard';
  Map<String,Json> quotes={};
  final costCenter=TextEditingController(),purpose=TextEditingController();
  final geo=configuredGeo();
  List<GeoPoint> routePoints=[];
  bool routeSimulated=true,loading=false;
  String? error;
  BusinessPortalState get portal=>widget.portal;
  RiderController get c=>portal.rider;
  Future<void> choose(bool first)async{
    final place=await showWsRiderBottomSheet<Place>(context:context,isScrollControlled:true,useSafeArea:true,builder:(_)=>PlaceSearchSheet(
      geo:geo,title:first?'Business pickup':'Business destination',initial:first?pickup:dropoff,savedPlaces:c.savedPlaces));
    if(place!=null&&mounted){
      setState((){if(first){pickup=place;}else{dropoff=place;}quotes={};routePoints=[];error=null;});
      if(pickup!=null&&dropoff!=null)await estimate();
    }
  }
  Json body(String vehicle,{Place? from,Place? to,String? member})=>{
    'pickup':(from??pickup)!.toJson(),'dropoff':(to??dropoff)!.toJson(),
    'vehicle_type':vehicle,
    if((member??memberId)!=null)'member_user_id':member??memberId,
    'cost_center':costCenter.text.trim(),'purpose':purpose.text.trim(),
  };
  Future<void> estimate()async{
    if(loading||pickup==null||dropoff==null)return;
    final from=pickup!,to=dropoff!,target=memberId;
    setState((){loading=true;error=null;quotes={};});
    try{
      final result=await Future.wait(['standard','xl','premium'].map((t)async=>MapEntry(t,asJson(await c.api.request('POST','/business/rides/estimate',body:body(t,from:from,to:to,member:target))))));
      if(mounted&&pickup==from&&dropoff==to&&memberId==target)setState(()=>quotes=Map.fromEntries(result));
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    try{
      final route=await geo.route(point(from),point(to));
      if(mounted&&pickup==from&&dropoff==to)setState((){routePoints=route.points;routeSimulated=route.simulated;});
    }catch(_){if(mounted&&pickup==from&&dropoff==to)setState((){routePoints=[point(from),point(to)];routeSimulated=true;});}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> book()async{
    final quote=quotes[type];
    if(quote==null||quote['eligible']!=true||portal.busy||loading)return;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(
      title:const Text('Confirm business booking'),
      content:Text('${pickup!.address}\n→ ${dropoff!.address}\n\n${money(asInt(quote['fare_cents']),portal.currency)} estimated. This reserves internal organization spend only; no real payment.'),
      actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Not now')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirm business ride'))],
    ));
    if(yes!=true||!mounted)return;
    final result=await portal.action('POST','/business/rides',body:body(type));
    if(result!=null&&mounted){
      setState((){pickup=null;dropoff=null;quotes={};routePoints=[];costCenter.clear();purpose.clear();});
      widget.onBooked();
    }
  }
  @override
  Widget build(BuildContext context)=>ListenableBuilder(listenable:portal,builder:(context,_){
    final p=pickup,d=dropoff,quote=quotes[type];
    final eligibleMembers=portal.members.where((m)=>m['active']==true).toList();
    final effectiveMember=memberId??portal.membership['user_id']?.toString();
    final selectedMember=eligibleMembers.any((m)=>m['user_id'].toString()==effectiveMember)?effectiveMember:null;
    return contentWidth(ListView(padding:const EdgeInsets.all(WsSpace.s400),children:[
      const WsRiderSectionHeader(eyebrow:'Business / Book',title:'Request business ride',subtitle:'Your organization ledger reserves spend before dispatch.'),
      if(portal.error!=null)StatusBanner(message:portal.error!,error:true),
      if(error!=null)StatusBanner(message:error!,error:true),
      if(portal.organization['active']==false)const StatusBanner(message:'Organization is not accepting bookings.',error:true),
      const SizedBox(height:WsSpace.s400),
      if(portal.manager&&eligibleMembers.isNotEmpty)...[
        WsSelect<String>(value:selectedMember,label:'Employee to book for',options:eligibleMembers.map((m)=>WsSelectOption(value:m['user_id'].toString(),label:(m['name']??m['email']).toString())).toList(),
          onChanged:(v){if(!loading&&!portal.busy){setState((){memberId=v;quotes={};});if(p!=null&&d!=null)estimate();}}),
        const SizedBox(height:WsSpace.s300),
      ],
      WsRiderMapHero(statusLabel:configuredTiles==null?'SCHEMATIC MAP':'PROVIDER MAP',child:SizedBox(height:MediaQuery.sizeOf(context).width<600?220:270,child:RideMap(
        markers:[if(p!=null)RideMarker(id:'pickup',point:point(p),label:p.address,kind:RideMarkerKind.pickup),if(d!=null)RideMarker(id:'dropoff',point:point(d),label:d.address,kind:RideMarkerKind.dropoff)],
        route:routePoints,simulatedRoute:routeSimulated,tileConfig:configuredTiles,center:p!=null?point(p):null,
      ))),
      if(mapboxConfigured&&!routeSimulated&&routePoints.isNotEmpty)Text('Directions powered by Mapbox',style:WsType.labelSmall.copyWith(color:context.ws.contentSecondary)),
      const SizedBox(height:WsSpace.s300),
      WsRiderCard(child:Column(children:[
        WsRiderListTile(title:Text(p?.address??'Pickup location'),subtitle:const Text('Business origin'),leading:const Icon(Icons.radio_button_checked),trailing:const Icon(Icons.chevron_right),onTap:loading||portal.busy?null:()=>choose(true)),
        const WsRiderDivider(),
        WsRiderListTile(title:Text(d?.address??'Where to?'),subtitle:const Text('Business destination'),leading:const Icon(Icons.location_on_outlined),trailing:const Icon(Icons.chevron_right),onTap:loading||portal.busy?null:()=>choose(false)),
      ])),
      const SizedBox(height:WsSpace.s300),
      WsRiderTextField(controller:costCenter,decoration:const InputDecoration(labelText:'Cost center (optional)'),maxLength:100),
      const SizedBox(height:WsSpace.s300),
      WsRiderTextField(controller:purpose,decoration:const InputDecoration(labelText:'Trip purpose (optional)'),maxLength:300,maxLines:2),
      const SizedBox(height:WsSpace.s300),
      if(loading||portal.busy)const WsRiderLinearProgress(),
      if(p!=null&&d!=null&&quotes.isEmpty)WsButton(label:'Get business fares',kind:WsButtonKind.primary,fullWidth:true,onPressed:loading||portal.busy?null:estimate),
      if(quotes.isNotEmpty)...[
        const WsRiderSectionHeader(eyebrow:'Choose vehicle / Budget',title:'Business fare estimates'),
        for(final t in ['standard','xl','premium'])WsRiderFareTile(
          label:typeTitle(t),description:quotes[t]?['eligible']==true?'Within current spend limit':'Spend limit exceeded',
          price:money(asInt(quotes[t]?['fare_cents']),portal.currency),icon:typeIcon(t),selected:t==type,
          onPressed:quotes[t]?['eligible']==true&&!loading&&!portal.busy?()=>setState(()=>type=t):null,
        ),
        if(quote!=null)Text('Remaining eligible spend: ${money(asInt(quote['bookable_remaining_cents']),portal.currency)}',style:WsType.paragraphSmall.copyWith(color:context.ws.contentSecondary)),
        const SizedBox(height:WsSpace.s300),
        const StatusBanner(message:'Internal test ledger only. The backend rechecks eligibility and available monthly limits atomically when you confirm.'),
        const SizedBox(height:WsSpace.s400),
        WsButton(label:'Confirm business booking',kind:WsButtonKind.primary,fullWidth:true,onPressed:quote?['eligible']==true&&!portal.busy&&!loading?book:null),
      ],
    ]));
  });
  @override
  void dispose(){costCenter.dispose();purpose.dispose();super.dispose();}
}

class BusinessTrips extends StatelessWidget{
  final BusinessPortalState portal;
  const BusinessTrips({super.key,required this.portal});
  @override
  Widget build(BuildContext context)=>ListenableBuilder(listenable:portal,builder:(context,_)=>contentWidth(WsRiderRefresh(onRefresh:portal.refresh,child:ListView(
    physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.all(WsSpace.s400),children:[
      WsRiderSectionHeader(eyebrow:'Business / Trip ledger',title:portal.manager?'Organization trips':'My business trips',subtitle:'Reserved, completed and voided internal ledger records.'),
      if(portal.loading)const WsRiderLinearProgress(),
      if(portal.error!=null)StatusBanner(message:portal.error!,error:true),
      if(portal.trips.isEmpty&&!portal.loading)const EmptyPanel(icon:Icons.receipt_long_outlined,title:'No business trips yet',subtitle:'Confirmed business rides appear here.'),
      for(final r in portal.trips)BusinessTripCard(record:r,portal:portal),
      if(portal.nextCursor!=null)WsRiderTextButton.icon(onPressed:portal.loading?null:()=>portal.refresh(append:true),icon:const Icon(Icons.expand_more),label:const Text('Load older trips')),
    ],
  ))));
}
class BusinessTripCard extends StatelessWidget{
  final Json record;
  final BusinessPortalState portal;
  const BusinessTripCard({super.key,required this.record,required this.portal});
  @override
  Widget build(BuildContext context){
    final ride=Ride(asJson(record['ride']));
    return WsRiderCard(child:WsRiderListTile(
      leading:WsRiderAvatar(child:Icon(typeIcon(ride.vehicleType))),
      title:Text(ride.dropoff.address),
      subtitle:Text('${record['member_name']??'Member'} · ${statusTitle(ride.status)} · ${money(asInt(record['fare_cents']),(record['currency']??portal.currency).toString())}'),
      trailing:WsBadge(label:(record['billing_status']??'reserved').toString().toUpperCase(),tone:record['billing_status']=='posted'?WsTone.positive:record['billing_status']=='void'?WsTone.neutral:WsTone.accent),
      onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>BusinessTripDetail(portal:portal,recordId:record['id'].toString(),initial:record))),
    ));
  }
}

class BusinessTripDetail extends StatefulWidget{
  final BusinessPortalState portal;
  final String recordId;
  final Json initial;
  const BusinessTripDetail({super.key,required this.portal,required this.recordId,required this.initial});
  @override
  State<BusinessTripDetail> createState()=>_BusinessTripDetailState();
}
class _BusinessTripDetailState extends State<BusinessTripDetail> with WidgetsBindingObserver{
  late Json record=widget.initial;
  bool loading=false,busy=false,foreground=true;
  String? error;
  Timer? timer;
  BusinessPortalState get portal=>widget.portal;
  RiderController get c=>portal.rider;
  String get path=>'/business/rides/${Uri.encodeComponent(widget.recordId)}';
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)refresh();});
    timer=Timer.periodic(const Duration(seconds:5),(_){if(mounted&&foreground&&Ride(asJson(record['ride'])).active)refresh();});
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){foreground=state==AppLifecycleState.resumed;if(foreground)refresh();}
  Future<void> refresh()async{
    if(loading||busy||!mounted||c.user==null)return;
    setState(()=>loading=true);
    try{final result=asJson(await c.api.request('GET',path));if(mounted)setState((){record=result;error=null;});}
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> cancel()async{
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Cancel business ride?'),
      content:const Text('A pre-pickup cancellation releases reserved organization spend. No real payment is involved.'),
      actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Keep ride')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Cancel ride'))],
    ));
    if(yes!=true||!mounted)return;
    setState(()=>busy=true);
    try{final result=await portal.action('POST','$path/cancel',body:{'reason':'Cancelled in business portal'});
      if(result==null)throw ApiException(portal.error??'Cancellation was not confirmed.');
      if(mounted)setState(()=>record=result);
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context){
    final ride=Ride(asJson(record['ride'])),location=ride.driverLocation,vehicle=asJson(ride.data['vehicle']);
    final driver=location['lat']!=null&&location['lng']!=null?GeoPoint(asDouble(location['lat']),asDouble(location['lng'])):null;
    return Scaffold(appBar:WsRiderAppBar(title:const Text('Business trip'),actions:[WsRiderIconButton(tooltip:'Refresh business trip',onPressed:loading?null:refresh,icon:const Icon(Icons.refresh))]),
      body:c.user==null?const Center(child:Text('Sign in to access this business trip.')):contentWidth(WsRiderRefresh(onRefresh:refresh,child:ListView(
        padding:const EdgeInsets.all(WsSpace.s400),children:[
          WsSwitcher(switchKey:ride.status,kind:WsSwitchKind.fadeThrough,child:WsRiderSectionHeader(eyebrow:'Business / Trip tracking',title:statusTitle(ride.status),subtitle:'Member: ${record['member_name']??''}',trailing:WsBadge(label:(record['billing_status']??'reserved').toString().toUpperCase(),tone:WsTone.accent))),
          if(error!=null)StatusBanner(message:error!,error:true),
          if(loading||busy)const WsRiderLinearProgress(),
          const SizedBox(height:WsSpace.s300),
          WsRiderMapHero(statusLabel:'TRIP ROUTE',child:SizedBox(height:MediaQuery.sizeOf(context).width<600?250:330,child:RideMap(markers:[
            RideMarker(id:'pickup',point:point(ride.pickup),label:ride.pickup.address,kind:RideMarkerKind.pickup),
            RideMarker(id:'dropoff',point:point(ride.dropoff),label:ride.dropoff.address,kind:RideMarkerKind.dropoff),
            if(driver!=null&&ride.active)RideMarker(id:'driver',point:driver,label:'Driver last reported location',kind:RideMarkerKind.driver),
          ],route:[point(ride.pickup),point(ride.dropoff)],simulatedRoute:true,tileConfig:configuredTiles,center:driver??point(ride.pickup)))),
          if(ride.status!='cancelled')TripTimeline(ride:ride),
          WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            WsRiderListTile(title:Text(ride.pickup.address),subtitle:const Text('Pickup'),leading:const Icon(Icons.radio_button_checked)),
            WsRiderListTile(title:Text(ride.dropoff.address),subtitle:const Text('Destination'),leading:const Icon(Icons.location_on_outlined)),
            const WsRiderDivider(),
            Text('Driver: ${ride.data['driver_name']??'Not assigned'}'),
            if(vehicle.isNotEmpty)Text('${vehicle['color']??''} ${vehicle['make']??''} ${vehicle['model']??''} · plate ${vehicle['plate']??'Unavailable'}'),
            const WsRiderDivider(),
            Text('Cost center: ${record['cost_center']?.toString().isNotEmpty==true?record['cost_center']:'Not specified'}'),
            if(record['purpose']?.toString().isNotEmpty==true)Text('Purpose: ${record['purpose']}'),
            _LedgerMetric(label:'Internal trip fare',cents:asInt(record['fare_cents']),currency:(record['currency']??portal.currency).toString()),
            const StatusBanner(message:'Business test ledger. No real payment is made. Route preview is schematic, not navigation.'),
          ])),
          if(['requested','accepted','arrived'].contains(ride.status))WsRiderTextButton(onPressed:busy?null:cancel,child:const Text('Cancel business ride')),
          if(ride.active&&ride.data['rider_id'].toString()==c.user?['id'].toString())
            WsRiderOutlinedButton.icon(onPressed:()=>showSafety(context,c,ride),icon:const Icon(Icons.shield_outlined),label:const Text('Trip safety')),
          if(ride.status=='completed'&&ride.data['rider_id'].toString()==c.user?['id'].toString()&&!c.ratedIds.contains(ride.id)&&ride.data['rating']==null)
            WsRiderOutlinedButton.icon(onPressed:()=>showRating(context,c,ride),icon:const Icon(Icons.star_border),label:const Text('Rate your driver')),
          if(ride.active&&ride.driverId.isNotEmpty&&ride.data['rider_id'].toString()==c.user?['id'].toString())
            WsRiderOutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>TripChatScreen(controller:c,ride:ride))),icon:const Icon(Icons.chat_bubble_outline),label:const Text('Message driver')),
        ],
      ))),
    );
  }
  @override
  void dispose(){timer?.cancel();WidgetsBinding.instance.removeObserver(this);super.dispose();}
}

