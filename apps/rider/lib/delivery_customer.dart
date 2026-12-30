part of 'main.dart';

String newCheckoutKey(String prefix)=>'$prefix-${DateTime.now().microsecondsSinceEpoch}-${math.Random.secure().nextInt(1<<30)}';

class DeliveryOrder {
  final Json data;
  DeliveryOrder(this.data);
  String get id => (data['id']??'').toString();
  String get status => (data['status']??'requested').toString();
  Place get pickup => Place.fromJson(data['pickup']);
  Place get dropoff => Place.fromJson(data['dropoff']);
  String get size => (data['package_size']??'').toString();
  int get cents => asInt(data['fare_cents']);
  String get currency => (data['currency']??'USD').toString();
  bool get active=>!['delivered','cancelled'].contains(status);
  bool get cancellable=>['requested','accepted'].contains(status);
}
String deliveryStatus(String value)=>switch(value){
  'requested'=>'Finding a courier','accepted'=>'Courier assigned','picked_up'=>'Package picked up',
  'in_transit'=>'On the way','delivered'=>'Delivered','cancelled'=>'Delivery cancelled',_=>value.replaceAll('_',' ')
};

class CustomerDeliveryScreen extends StatefulWidget{
  final RiderController controller;
  final bool active,showFood;
  const CustomerDeliveryScreen({super.key,required this.controller,this.active=true,this.showFood=false});
  @override
  State<CustomerDeliveryScreen> createState()=>_CustomerDeliveryScreenState();
}
class _CustomerDeliveryScreenState extends State<CustomerDeliveryScreen> with WidgetsBindingObserver{
  List<DeliveryOrder> orders=[];
  String? error;
  bool loading=false,foreground=true;
  Timer? timer;
  RiderController get c=>widget.controller;
  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted&&widget.active)refresh();});
    timer=Timer.periodic(const Duration(seconds:10),(_){if(mounted&&widget.active&&foreground&&orders.any((o)=>o.active))refresh(silent:true);});
  }
  @override
  void didUpdateWidget(covariant CustomerDeliveryScreen oldWidget){
    super.didUpdateWidget(oldWidget);
    if(widget.active&&!oldWidget.active)WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)refresh();});
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(foreground&&widget.active)refresh(silent:true);
  }
  Future<void> refresh({bool silent=false})async{
    if(loading||!mounted||c.user==null)return;
    setState(()=>loading=true);
    try{
      final raw=await c.api.request('GET','/deliveries');
      if(!mounted)return;
      final fresh=c.api.items(raw,'deliveries').map((x)=>DeliveryOrder(asJson(x))).toList();
      setState((){orders=fresh;error=null;});
    }catch(e){if(mounted)setState(()=>error='Unable to refresh deliveries. $e');}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> newDelivery()async{
    final created=await Navigator.of(context).push<DeliveryOrder>(MaterialPageRoute(builder:(_)=>DeliveryBookingPage(controller:c)));
    if(created!=null&&mounted){
      await refresh();
      if(!mounted)return;
      await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>DeliveryDetailPage(controller:c,deliveryId:created.id,initial:created)));
      if(mounted)refresh();
    }
  }
  @override
  Widget build(BuildContext context)=>contentWidth(WsRiderRefresh(onRefresh:refresh,child:ListView(
    physics:const AlwaysScrollableScrollPhysics(),
    padding:const EdgeInsets.fromLTRB(WsSpace.s400,WsSpace.s200,WsSpace.s400,WsSpace.s600),
    children:[
      WsRiderSectionHeader(eyebrow:'Wall Street / Courier',title:'Send a package',
        subtitle:c.isBusinessUser?'Courier services are separate test delivery records, not the business trip ledger.':'Book and track a local courier delivery.'),
      const SizedBox(height:WsSpace.s400),
      WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const WsRiderSectionHeader(eyebrow:'Pickup → Drop-off',title:'New delivery',subtitle:'Choose locations, describe the parcel and get a server quote.'),
        const SizedBox(height:WsSpace.s300),
        WsButton(label:'Request a delivery',kind:WsButtonKind.primary,fullWidth:true,leadingIcon:Icons.local_shipping_outlined,onPressed:newDelivery),
      ])),
      if(widget.showFood) ...[
        const SizedBox(height:WsSpace.s300),
        WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const WsRiderSectionHeader(eyebrow:'Market / Merchants',title:'Food & market',subtitle:'Browse merchant menus, get server-priced totals, order and track fulfillment.'),
          const SizedBox(height:WsSpace.s300),
          WsButton(label:'Browse food and stores',kind:WsButtonKind.primary,fullWidth:true,leadingIcon:Icons.restaurant_menu,onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>FoodCustomerPage(controller:c)))),
        ])),
      ],
      const SizedBox(height:WsSpace.s400),
      const WsRiderSectionHeader(eyebrow:'Courier / Activity',title:'Your deliveries'),
      if(loading)const WsRiderLinearProgress(semanticsLabel:'Loading your deliveries'),
      if(error!=null)...[StatusBanner(message:error!,error:true),WsRiderTextButton(onPressed:loading?null:refresh,child:const Text('Retry'))],
      if(!loading&&orders.isEmpty&&error==null)const EmptyPanel(icon:Icons.inventory_2_outlined,title:'No deliveries yet',subtitle:'Your courier activity will appear here.'),
      for(final order in orders)WsRiderCard(child:WsRiderListTile(
        leading:const WsRiderAvatar(child:Icon(Icons.local_shipping_outlined)),
        title:Text(order.dropoff.address),
        subtitle:Text('${deliveryStatus(order.status)} • ${order.size} • ${money(order.cents,order.currency)}'),
        trailing:const Icon(Icons.chevron_right),
        onTap:()async{
          await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>DeliveryDetailPage(controller:c,deliveryId:order.id,initial:order)));
          if(mounted)refresh();
        },
      )),
      const SizedBox(height:WsSpace.s300),
      const StatusBanner(message:'Local test delivery workflow only. No live courier dispatch, external messages or real payment processing.'),
    ],
  )));
  @override
  void dispose(){timer?.cancel();WidgetsBinding.instance.removeObserver(this);super.dispose();}
}

class DeliveryBookingPage extends StatefulWidget{
  final RiderController controller;
  const DeliveryBookingPage({super.key,required this.controller});
  @override
  State<DeliveryBookingPage> createState()=>_DeliveryBookingPageState();
}
class _DeliveryBookingPageState extends State<DeliveryBookingPage>{
  final form=GlobalKey<FormState>();
  late final String checkoutKey=newCheckoutKey('parcel');
  final weight=TextEditingController(text:'1'), recipient=TextEditingController(),recipientPhone=TextEditingController(),
      sender=TextEditingController(),senderPhone=TextEditingController(),note=TextEditingController();
  Place? pickup,dropoff;
  String packageSize='small';
  bool contactless=false,busy=false;
  String? error;
  Json? quote;
  List<GeoPoint> routePoints=[];
  bool routeSimulated=true;
  final geo=configuredGeo();
  RiderController get c=>widget.controller;
  @override
  void initState(){super.initState();sender.text=(c.user?['name']??'').toString();senderPhone.text=(c.user?['phone']??'').toString();}
  Future<void> choose(bool first)async{
    final place=await showWsRiderBottomSheet<Place>(context:context,isScrollControlled:true,useSafeArea:true,builder:(_)=>PlaceSearchSheet(
      geo:geo,title:first?'Delivery pickup':'Delivery destination',initial:first?pickup:dropoff,savedPlaces:c.savedPlaces));
    if(place!=null&&mounted)setState((){if(first){pickup=place;}else{dropoff=place;}quote=null;routePoints=[];error=null;});
  }
  Future<void> setPin(GeoPoint pointValue)async{
    final isPickup=pickup==null;
    final address='Map pin (${pointValue.latitude.toStringAsFixed(4)}, ${pointValue.longitude.toStringAsFixed(4)})';
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(title:Text(isPickup?'Set pickup pin':'Set drop-off pin'),content:Text(address),
      actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Use pin'))],
    ));
    if(yes==true&&mounted)setState((){final place=Place(address,pointValue.latitude,pointValue.longitude);if(isPickup){pickup=place;}else{dropoff=place;}quote=null;routePoints=[];});
  }
  Json payload(){
    final kg=double.tryParse(weight.text.trim());
    if(pickup==null||dropoff==null)throw const ApiException('Choose pickup and drop-off first.');
    if(kg==null||!kg.isFinite||kg<=0)throw const ApiException('Enter a valid positive package weight.');
    return {'pickup':pickup!.toJson(),'dropoff':dropoff!.toJson(),'package_size':packageSize,'weight_kg':kg};
  }
  void resetQuote(){if(quote!=null)setState(()=>quote=null);}
  Future<void> getQuote()async{
    if(busy)return;
    setState((){busy=true;error=null;quote=null;});
    try{
      final body=payload();
      final response=asJson(await c.api.request('POST','/deliveries/quote',body:body));
      if(!mounted)return;
      if(payload().toString()!=body.toString()){setState(()=>error='Package details changed. Request a new quote.');return;}
      if(response['quote_id']==null)throw const ApiException('The server did not return a valid delivery quote.');
      setState(()=>quote=response);
      try{
        final route=await geo.route(point(pickup!),point(dropoff!));
        if(mounted)setState((){routePoints=route.points;routeSimulated=route.simulated;});
      }catch(_){if(mounted)setState((){routePoints=[point(pickup!),point(dropoff!)];routeSimulated=true;});}
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> requestDelivery()async{
    if(busy||quote==null||!(form.currentState?.validate()??false))return;
    final expiration=DateTime.tryParse((quote!['expires_at']??'').toString());
    if(expiration!=null&&expiration.isBefore(DateTime.now())){
      setState((){quote=null;error='Your quote expired. Please request a fresh quote.';});return;
    }
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(
      title:const Text('Confirm delivery'),
      content:Text('${pickup!.address}\n→ ${dropoff!.address}\n${money(asInt(quote!['fare_cents']),(quote!['currency']??'USD').toString())} estimated • local test delivery.'),
      actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Not now')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirm delivery'))],
    ));
    if(yes!=true||!mounted)return;
    setState((){busy=true;error=null;});
    try{
      final body=payload();
      final response=asJson(await c.api.request('POST','/deliveries',body:{
        ...body,'quote_id':quote!['quote_id'],'recipient_name':recipient.text.trim(),
        if(recipientPhone.text.trim().isNotEmpty)'recipient_phone':recipientPhone.text.trim(),
        if(sender.text.trim().isNotEmpty)'sender_name':sender.text.trim(),
        if(senderPhone.text.trim().isNotEmpty)'sender_phone':senderPhone.text.trim(),
        if(note.text.trim().isNotEmpty)'package_note':note.text.trim(),'contactless':contactless,
      },extraHeaders:{'Idempotency-Key':checkoutKey}));
      if(!mounted)return;
      final proof=response['proof_code']?.toString();
      // The one-time proof code is not persisted in local state or history.
      final persisted={...response}..remove('proof_code');
      final delivery=DeliveryOrder(persisted);
      if(delivery.id.isEmpty)throw const ApiException('Delivery response did not include an ID.');
      if(proof!=null&&proof.isNotEmpty)await showProofCode(context,proof);
      if(mounted)Navigator.pop(context,delivery);
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context){
    final p=pickup,d=dropoff,ws=context.ws;
    return Scaffold(appBar:const WsRiderAppBar(title:Text('New delivery')),body:SafeArea(child:contentWidth(ListView(
      padding:const EdgeInsets.all(WsSpace.s400),children:[
        const WsRiderSectionHeader(eyebrow:'Courier / New order',title:'Package delivery',subtitle:'Server-priced quote and local dispatch workflow.'),
        const SizedBox(height:WsSpace.s300),
        WsRiderMapHero(statusLabel:configuredTiles==null?'SCHEMATIC MAP':'PROVIDER MAP',child:SizedBox(height:250,child:RideMap(
          markers:[if(p!=null)RideMarker(id:'pickup',point:point(p),label:p.address,kind:RideMarkerKind.pickup),if(d!=null)RideMarker(id:'dropoff',point:point(d),label:d.address,kind:RideMarkerKind.dropoff)],
          route:routePoints,simulatedRoute:routeSimulated,tileConfig:configuredTiles,center:p!=null?point(p):null,onTap:busy?null:setPin,
        ))),
        if(mapboxConfigured&&routePoints.isNotEmpty&&!routeSimulated)Text('Directions powered by Mapbox',style:WsType.labelSmall.copyWith(color:ws.contentSecondary)),
        const SizedBox(height:WsSpace.s300),
        WsRiderCard(child:Column(children:[
          WsRiderListTile(title:Text(p?.address??'Pickup location'),subtitle:const Text('Where to collect the parcel'),leading:const Icon(Icons.radio_button_checked),trailing:const Icon(Icons.chevron_right),onTap:busy?null:()=>choose(true)),
          const WsRiderDivider(),
          WsRiderListTile(title:Text(d?.address??'Delivery destination'),subtitle:const Text('Where to deliver it'),leading:const Icon(Icons.location_on_outlined),trailing:const Icon(Icons.chevron_right),onTap:busy?null:()=>choose(false)),
        ])),
        const SizedBox(height:WsSpace.s400),
        Form(key:form,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          const WsRiderSectionHeader(eyebrow:'01 / Parcel',title:'Package details'),
          const SizedBox(height:WsSpace.s200),
          WsSelect<String>(value:packageSize,label:'Package size',options:const [
            WsSelectOption(value:'small',label:'Small'),WsSelectOption(value:'medium',label:'Medium'),WsSelectOption(value:'large',label:'Large'),
          ],onChanged:(v){if(!busy)setState((){packageSize=v;quote=null;});}),
          const SizedBox(height:WsSpace.s300),
          WsRiderFormField(controller:weight,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Weight (kg)'),
            onChanged:(_)=>resetQuote(),validator:(v){final n=double.tryParse(v??'');return n==null||!n.isFinite||n<=0?'Enter positive weight':null;}),
          const SizedBox(height:WsSpace.s300),
          WsRiderTextField(controller:note,maxLines:3,maxLength:500,decoration:const InputDecoration(labelText:'Package note (optional)')),
          const SizedBox(height:WsSpace.s500),
          const WsRiderSectionHeader(eyebrow:'02 / Contact details',title:'Sender and recipient',subtitle:'Enter only details needed to complete the delivery.'),
          const SizedBox(height:WsSpace.s200),
          WsRiderTextField(controller:sender,decoration:const InputDecoration(labelText:'Sender name (optional)')),
          const SizedBox(height:WsSpace.s300),
          WsRiderTextField(controller:senderPhone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'Sender phone (optional)')),
          const SizedBox(height:WsSpace.s300),
          WsRiderFormField(controller:recipient,decoration:const InputDecoration(labelText:'Recipient name'),validator:(v)=>(v?.trim().isEmpty??true)?'Enter recipient name':null),
          const SizedBox(height:WsSpace.s300),
          WsRiderTextField(controller:recipientPhone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'Recipient phone (optional)')),
          const SizedBox(height:WsSpace.s200),
          Align(alignment:Alignment.centerLeft,child:WsRiderFilterChip(label:const Text('Contactless delivery'),selected:contactless,onSelected:busy?null:(v)=>setState(()=>contactless=v))),
        ])),
        const SizedBox(height:WsSpace.s400),
        if(error!=null)StatusBanner(message:error!,error:true),
        if(busy)const WsRiderLinearProgress(semanticsLabel:'Getting delivery quote'),
        if(quote==null)WsButton(label:'Get delivery quote',kind:WsButtonKind.primary,fullWidth:true,onPressed:busy?null:getQuote)
        else...[
          WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            const WsRiderSectionHeader(eyebrow:'03 / Quote',title:'Estimated delivery fare'),
            const SizedBox(height:WsSpace.s200),
            Text(money(asInt(quote!['fare_cents']),(quote!['currency']??'USD').toString()),style:WsType.headingMedium.copyWith(color:ws.contentAccent)),
            Text('${asDouble(quote!['distance_km']).toStringAsFixed(1)} km · ${asDouble(quote!['duration_min']).round()} minutes'),
            if(quote!['expires_at']!=null)Text('Valid until ${noticeDate(context,DateTime.tryParse(quote!['expires_at'].toString()))}',style:WsType.paragraphSmall.copyWith(color:ws.contentSecondary)),
            const WsRiderDivider(),
            const StatusBanner(message:'Test delivery quote only. No real payment, courier dispatch or external recipient notification.'),
          ])),
          WsButton(label:'Request delivery',kind:WsButtonKind.primary,fullWidth:true,onPressed:busy?null:requestDelivery),
          WsRiderTextButton(onPressed:busy?null:getQuote,child:const Text('Refresh quote')),
        ],
      ],
    ))));
  }
  @override
  void dispose(){for(final t in [weight,recipient,recipientPhone,sender,senderPhone,note]){t.dispose();}super.dispose();}
}

Future<void> showProofCode(BuildContext context,String pin)async{
  await showDialog<void>(context:context,builder:(ctx)=>WsRiderDialog(
    title:const Text('Delivery proof code'),
    content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Share this one-time code securely with the intended recipient. The recipient should provide it only at the actual handoff.'),
      const SizedBox(height:WsSpace.s400),
      Semantics(label:'One-time delivery proof code',child:SelectableText(pin,style:WsType.headingMedium.copyWith(color:ctx.ws.contentAccent,fontWeight:FontWeight.w800,letterSpacing:3))),
      const SizedBox(height:WsSpace.s300),
      const StatusBanner(message:'This code is shown now and is not saved in your app history. A lost code can be rotated from the active delivery. No message is sent automatically.'),
    ]),
    actions:[WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Done'))],
  ));
}

Future<void> viewDeliveryReceipt(BuildContext context,RiderController c,DeliveryOrder delivery)async{
  await showDialog<void>(context:context,builder:(ctx)=>WsRiderDialog(
    title:const Text('Delivery record'),
    content:FutureBuilder<dynamic>(
      future:c.api.request('GET','/deliveries/${Uri.encodeComponent(delivery.id)}/receipt'),
      builder:(context,snapshot){
        if(snapshot.connectionState!=ConnectionState.done)return const WsRiderCircularProgress();
        if(snapshot.hasError)return StatusBanner(message:snapshot.error.toString(),error:true);
        final record=asJson(snapshot.data);
        final currency=(record['currency']??delivery.currency).toString();
        final fare=record['fare_cents']??record['amount_cents']??record['delivery_fee_cents'];
        return SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
          const StatusBanner(message:'Delivery fee record only; no real payment was made. This is not a food order subtotal.'),
          const SizedBox(height:WsSpace.s200),
          Text('Delivery: ${record['delivery_id']??delivery.id}'),
          if(fare!=null)_LedgerMetric(label:'Recorded delivery fare',cents:asInt(fare),currency:currency),
          if(record['status']!=null)Text('Status: ${record['status']}'),
          if(record['payment_status']!=null)Text('Payment: ${record['payment_status']}'),
          if(record['created_at']!=null)Text(noticeDate(context,DateTime.tryParse(record['created_at'].toString()))),
        ]));
      },
    ),
    actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))],
  ));
}

class DeliveryDetailPage extends StatefulWidget{
  final RiderController controller;
  final String deliveryId;
  final DeliveryOrder? initial;
  const DeliveryDetailPage({super.key,required this.controller,required this.deliveryId,this.initial});
  @override
  State<DeliveryDetailPage> createState()=>_DeliveryDetailPageState();
}
class _DeliveryDetailPageState extends State<DeliveryDetailPage> with WidgetsBindingObserver{
  DeliveryOrder? order;
  Json tracking={};
  List<Json> events=[];
  bool busy=false,loading=false,foreground=true;
  String? error;
  Timer? timer;
  RiderController get c=>widget.controller;
  String get path=>'/deliveries/${Uri.encodeComponent(widget.deliveryId)}';
  @override
  void initState(){
    super.initState();order=widget.initial;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)refresh();});
    timer=Timer.periodic(const Duration(seconds:5),(_){if(mounted&&foreground&&(order?.active??true))refresh();});
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){foreground=state==AppLifecycleState.resumed;if(foreground)refresh();}
  Future<void> refresh()async{
    if(loading||busy||!mounted||c.user==null)return;
    setState(()=>loading=true);
    try{
      final raw=asJson(await c.api.request('GET',path));
      if(!mounted)return;
      final fresh=DeliveryOrder(raw);
      setState(()=>order=fresh);
      final results=await Future.wait([c.api.request('GET','$path/tracking'),c.api.request('GET','$path/events')]);
      if(mounted)setState((){tracking=asJson(results[0]);events=c.api.items(results[1],'events').map(asJson).toList();error=null;});
    }catch(e){if(mounted)setState(()=>error='Could not refresh delivery. $e');}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> cancelOrder()async{
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(
      title:const Text('Cancel this delivery?'),content:const Text('Cancellation is allowed before collection.'),
      actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Keep delivery')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Cancel delivery'))],
    ));
    if(yes!=true||!mounted)return;
    setState(()=>busy=true);
    try{
      final raw=asJson(await c.api.request('POST','$path/cancel',body:{'reason':'Cancelled by sender'}));
      if(mounted)setState(()=>order=DeliveryOrder(raw));
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted){setState(()=>busy=false);refresh();}}
  }
  Future<void> rotateCode()async{
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Generate new proof code?'),
      content:const Text('The previous recipient code will stop working. Share the new code securely only with the intended recipient.'),
      actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Keep code')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Generate code'))],
    ));
    if(yes!=true||!mounted)return;
    setState(()=>busy=true);
    try{
      final result=asJson(await c.api.request('POST','$path/proof-code'));
      final pin=result['proof_code']?.toString();
      if(pin==null||pin.isEmpty)throw const ApiException('Server did not return a proof code.');
      if(mounted)await showProofCode(context,pin);
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context){
    final d=order;
    return Scaffold(appBar:WsRiderAppBar(title:const Text('Delivery tracking'),actions:[WsRiderIconButton(tooltip:'Refresh tracking',onPressed:loading||busy?null:refresh,icon:const Icon(Icons.refresh))]),
      body:c.user==null?const Center(child:Text('Sign in to view your delivery.')):d==null?Center(child:error!=null?StatusBanner(message:error!,error:true):const WsRiderCircularProgress()):contentWidth(WsRiderRefresh(onRefresh:refresh,child:ListView(
        padding:const EdgeInsets.all(WsSpace.s400),children:[
          WsSwitcher(switchKey:d.status,kind:WsSwitchKind.fadeThrough,child:WsRiderSectionHeader(eyebrow:'Courier / Tracking',title:deliveryStatus(d.status),subtitle:'${d.size.toUpperCase()} PACKAGE · ${money(d.cents,d.currency)} estimated',trailing:WsBadge(label:d.active?'ACTIVE':'ENDED',tone:d.active?WsTone.accent:WsTone.neutral))),
          if(loading||busy)const WsRiderLinearProgress(semanticsLabel:'Updating delivery'),
          if(error!=null)StatusBanner(message:error!,error:true),
          const SizedBox(height:WsSpace.s300),
          WsRiderMapHero(statusLabel:'PACKAGE ROUTE',child:SizedBox(height:MediaQuery.sizeOf(context).width<600?250:330,child:RideMap(
            markers:[
              RideMarker(id:'pickup',point:point(d.pickup),label:d.pickup.address,kind:RideMarkerKind.pickup),
              RideMarker(id:'dropoff',point:point(d.dropoff),label:d.dropoff.address,kind:RideMarkerKind.dropoff),
              if(_courierPoint(d,tracking)!=null&&d.active)RideMarker(id:'courier',point:_courierPoint(d,tracking)!,label:'Courier last reported location',kind:RideMarkerKind.driver),
            ],route:[point(d.pickup),point(d.dropoff)],simulatedRoute:true,tileConfig:configuredTiles,center:point(d.pickup),
          ))),
          const SizedBox(height:WsSpace.s300),
          WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            WsRiderListTile(title:Text(d.pickup.address),subtitle:const Text('Pickup'),leading:const Icon(Icons.radio_button_checked)),
            WsRiderListTile(title:Text(d.dropoff.address),subtitle:const Text('Destination'),leading:const Icon(Icons.location_on_outlined)),
            const WsRiderDivider(),
            Text('Recipient: ${d.data['recipient_name']??'Not provided'}'),
            Text('Courier: ${d.data['courier_name']??'Not assigned'}'),
            if(d.active&&_courierPoint(d,tracking)!=null)
              Text('Last reported courier position. Route preview is not navigation.',style:WsType.paragraphSmall.copyWith(color:context.ws.contentSecondary)),
          ])),
          if(d.active)WsRiderOutlinedButton.icon(onPressed:busy?null:rotateCode,icon:const Icon(Icons.key_outlined),label:const Text('Rotate recipient proof code')),
          if(d.cancellable)WsRiderTextButton(onPressed:busy?null:cancelOrder,child:const Text('Cancel delivery')),
          if(d.status=='delivered')...[
            const StatusBanner(message:'The server reports proof of delivery recorded. No real payment was made.'),
            WsRiderOutlinedButton.icon(onPressed:()=>viewDeliveryReceipt(context,c,d),icon:const Icon(Icons.receipt_long_outlined),label:const Text('View delivery record')),
          ],
          const SizedBox(height:WsSpace.s400),
          const WsRiderSectionHeader(eyebrow:'Package / Timeline',title:'Delivery events'),
          if(events.isEmpty)const Text('No additional events returned.'),
          for(final e in events)WsRiderCard(child:WsRiderListTile(title:Text(deliveryStatus((e['status']??e['type']??e['event_type']??'Update').toString())),
            subtitle:Text(noticeDate(context,DateTime.tryParse((e['created_at']??'').toString()))),leading:const Icon(Icons.history))),
          const SizedBox(height:WsSpace.s400),
          const StatusBanner(message:'Local test delivery. No live payment or automatic recipient notifications.'),
        ],
      )))
    );
  }
  GeoPoint? _courierPoint(DeliveryOrder delivery,Json data){
    final location=asJson(data['courier_location']??delivery.data['courier_location']);
    if(location['lat']==null||location['lng']==null)return null;
    return GeoPoint(asDouble(location['lat']),asDouble(location['lng']));
  }
  @override
  void dispose(){timer?.cancel();WidgetsBinding.instance.removeObserver(this);super.dispose();}
}

