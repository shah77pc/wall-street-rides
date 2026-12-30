part of 'main.dart';

class FoodOrder {
  final Json data;
  FoodOrder(this.data);
  String get id=>(data['id']??'').toString();
  String get store=>(data['store_name']??'Store').toString();
  String get status=>(data['status']??'placed').toString();
  String get fulfillment=>(data['fulfillment_status']??'').toString();
  String? get deliveryId=>data['delivery_id']?.toString();
  String get currency=>(data['currency']??'USD').toString();
  int get total=>asInt(data['total_cents']);
  bool get active=>status!='cancelled'&&!['delivered','delivery_cancelled'].contains(fulfillment);
  bool get cancellable=>['placed','accepted','preparing'].contains(status)||(status=='ready'&&['requested','accepted','cancelled'].contains(data['delivery_status']));
}
String foodStatus(FoodOrder order){
  if(order.status=='cancelled')return 'Order cancelled';
  if(order.fulfillment.isNotEmpty&&order.fulfillment!=order.status){
    return switch(order.fulfillment){
      'ready'=>'Ready for courier','courier_assigned'=>'Courier assigned','picked_up'=>'Collected from store',
      'in_transit'=>'On the way','delivered'=>'Order delivered','delivery_cancelled'=>'Delivery cancelled',
      _=>order.fulfillment.replaceAll('_',' '),
    };
  }
  return switch(order.status){
    'placed'=>'Order placed','accepted'=>'Store accepted','preparing'=>'Preparing your order','ready'=>'Ready for courier',_=>order.status.replaceAll('_',' '),
  };
}

class FoodCustomerPage extends StatefulWidget{
  final RiderController controller;
  const FoodCustomerPage({super.key,required this.controller});
  @override
  State<FoodCustomerPage> createState()=>_FoodCustomerPageState();
}
class _FoodCustomerPageState extends State<FoodCustomerPage>{
  List<Json> stores=[];
  List<FoodOrder> orders=[];
  bool loading=false;
  String? error;
  RiderController get c=>widget.controller;
  @override
  void initState(){super.initState();WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)refresh();});}
  Future<void> refresh()async{
    if(loading||c.user==null)return;
    setState(()=>loading=true);
    try{
      final result=await Future.wait([c.api.request('GET','/commerce/stores'),c.api.request('GET','/food/orders')]);
      if(mounted)setState((){stores=c.api.items(result[0],'stores').map(asJson).toList();orders=c.api.items(result[1],'orders').map((e)=>FoodOrder(asJson(e))).toList();error=null;});
    }catch(e){if(mounted)setState(()=>error='Could not load stores and orders. $e');}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> openStore(Json store)async{
    final created=await Navigator.push<FoodOrder>(context,MaterialPageRoute(builder:(_)=>FoodMenuPage(controller:c,store:store)));
    if(created!=null&&mounted){await refresh();if(mounted)await openOrder(created);}
  }
  Future<void> openOrder(FoodOrder order)async{
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>FoodOrderPage(controller:c,orderId:order.id,initial:order)));
    if(mounted)refresh();
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:WsRiderAppBar(title:const Text('Food & market'),actions:[WsRiderIconButton(tooltip:'Refresh stores and orders',onPressed:loading?null:refresh,icon:const Icon(Icons.refresh))]),
    body:c.user==null?const Center(child:Text('Sign in to browse stores.')):contentWidth(WsRiderRefresh(onRefresh:refresh,child:ListView(
      physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.all(WsSpace.s400),children:[
        const WsRiderSectionHeader(eyebrow:'Wall Street / Market',title:'Food and goods',subtitle:'Browse available merchant menus. Orders are persistent local test records.'),
        if(loading)const WsRiderLinearProgress(semanticsLabel:'Loading stores'),
        if(error!=null)StatusBanner(message:error!,error:true),
        const SizedBox(height:WsSpace.s300),
        if(stores.isEmpty&&!loading&&error==null)const EmptyPanel(icon:Icons.storefront_outlined,title:'No stores available',subtitle:'Merchant stores will appear when active.'),
        for(final store in stores)WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[
            const WsRiderAvatar(radius:27,child:Icon(Icons.storefront_outlined)),
            const SizedBox(width:WsSpace.s300),
            Expanded(child:Text((store['name']??'Store').toString(),style:WsType.headingSmall.copyWith(color:context.ws.contentPrimary))),
            WsBadge(label:store['open']==true?'OPEN':'CLOSED',tone:store['open']==true?WsTone.positive:WsTone.neutral),
          ]),
          if(store['description']?.toString().isNotEmpty==true)Padding(padding:const EdgeInsets.symmetric(vertical:WsSpace.s200),child:Text(store['description'].toString())),
          Text(Place.fromJson(store['pickup']).address,style:WsType.paragraphSmall.copyWith(color:context.ws.contentSecondary)),
          const SizedBox(height:WsSpace.s300),
          WsButton(label:'View menu',kind:WsButtonKind.primary,fullWidth:true,leadingIcon:Icons.restaurant_menu,onPressed:store['open']==true?()=>openStore(store):null),
        ])),
        const SizedBox(height:WsSpace.s500),
        const WsRiderSectionHeader(eyebrow:'Orders / Activity',title:'Your orders'),
        if(orders.isEmpty&&!loading)const EmptyPanel(icon:Icons.receipt_long_outlined,title:'No orders yet',subtitle:'Orders and courier fulfillment status will appear here.'),
        for(final order in orders)WsRiderCard(child:WsRiderListTile(
          leading:const Icon(Icons.shopping_bag_outlined),
          title:Text(order.store),subtitle:Text('${foodStatus(order)} · ${money(order.total,order.currency)}'),
          trailing:const Icon(Icons.chevron_right),onTap:()=>openOrder(order),
        )),
        const SizedBox(height:WsSpace.s300),
        const StatusBanner(message:'Test marketplace only. No real payment, merchant service or delivery is purchased.'),
      ],
    ))));
}

class FoodMenuPage extends StatefulWidget{
  final RiderController controller;
  final Json store;
  const FoodMenuPage({super.key,required this.controller,required this.store});
  @override
  State<FoodMenuPage> createState()=>_FoodMenuPageState();
}
class _FoodMenuPageState extends State<FoodMenuPage>{
  List<Json> items=[];
  final Map<String,int> quantities={};
  bool loading=false;
  String? error;
  RiderController get c=>widget.controller;
  String get storeId=>widget.store['id'].toString();
  String get currency=>(widget.store['currency']??(items.isEmpty?null:items.first['currency'])??'USD').toString();
  int get count=>quantities.values.fold(0,(a,b)=>a+b);
  int get subtotal=>items.fold(0,(int sum,Json item)=>sum+asInt(item['price_cents'])*(quantities[item['id'].toString()]??0));
  @override
  void initState(){super.initState();WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)refresh();});}
  Future<void> refresh()async{
    if(loading)return;
    setState(()=>loading=true);
    try{
      final raw=await c.api.request('GET','/commerce/stores/${Uri.encodeComponent(storeId)}/menu');
      if(mounted)setState((){items=c.api.items(raw,'items').map(asJson).toList();quantities.removeWhere((id,_)=>!items.any((i)=>i['id'].toString()==id&&i['available']==true));error=null;});
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);}
  }
  void change(Json item,int delta){
    final id=item['id'].toString();
    final next=(quantities[id]??0)+delta;
    if(next<0||next>20)return;
    setState((){if(next==0){quantities.remove(id);}else{quantities[id]=next;}});
  }
  Future<void> checkout()async{
    final selected=[
      for(final item in items)if((quantities[item['id'].toString()]??0)>0)
        {...item,'quantity':quantities[item['id'].toString()]},
    ];
    if(selected.isEmpty)return;
    final result=await Navigator.push<FoodOrder>(context,MaterialPageRoute(builder:(_)=>FoodCheckoutPage(controller:c,store:widget.store,selected:selected)));
    if(result!=null&&mounted)Navigator.pop(context,result);
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:WsRiderAppBar(title:Text((widget.store['name']??'Menu').toString()),actions:[WsRiderIconButton(tooltip:'Refresh menu',onPressed:loading?null:refresh,icon:const Icon(Icons.refresh))]),
    body:SafeArea(child:Column(children:[
      Expanded(child:contentWidth(WsRiderRefresh(onRefresh:refresh,child:ListView(
        padding:const EdgeInsets.all(WsSpace.s400),children:[
          WsRiderSectionHeader(eyebrow:'Market / Menu',title:(widget.store['name']??'Menu').toString(),subtitle:Place.fromJson(widget.store['pickup']).address),
          if(loading)const WsRiderLinearProgress(),
          if(error!=null)StatusBanner(message:error!,error:true),
          if(items.isEmpty&&!loading)const EmptyPanel(icon:Icons.restaurant_menu,title:'No menu items',subtitle:'Check back when the store has products.'),
          for(final item in items)WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text((item['category']??'Menu item').toString().toUpperCase(),style:WsType.labelSmall.copyWith(color:context.ws.contentSecondary)),
            const SizedBox(height:WsSpace.s100),
            Text((item['name']??'Item').toString(),style:WsType.headingSmall.copyWith(color:context.ws.contentPrimary)),
            if(item['description']?.toString().isNotEmpty==true)Text(item['description'].toString()),
            const SizedBox(height:WsSpace.s200),
            Row(children:[
              Expanded(child:Text(money(asInt(item['price_cents']),(item['currency']??currency).toString()),style:WsType.labelMedium.copyWith(color:context.ws.contentAccent,fontWeight:FontWeight.w800))),
              if(item['available']==true)...[
                WsRiderIconButton(tooltip:'Remove ${item['name']}',onPressed:(quantities[item['id'].toString()]??0)>0?()=>change(item,-1):null,icon:const Icon(Icons.remove)),
                Semantics(label:'Quantity',child:Text('${quantities[item['id'].toString()]??0}')),
                WsRiderIconButton(tooltip:'Add ${item['name']}',onPressed:(quantities[item['id'].toString()]??0)<20?()=>change(item,1):null,icon:const Icon(Icons.add)),
              ]else const WsBadge(label:'UNAVAILABLE',tone:WsTone.neutral),
            ]),
          ])),
          const SizedBox(height:WsSpace.s300),
          const Text('Menu amounts are estimates until checkout returns a server quote.'),
        ],
      )))),
      if(count>0)
        Container(
          padding:const EdgeInsets.all(WsSpace.s400),
          decoration:BoxDecoration(color:context.ws.backgroundSecondary,border:Border(top:BorderSide(color:context.ws.borderOpaque))),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
            Text('$count item${count==1?'':'s'} · Menu subtotal ${money(subtotal,currency)}',style:WsType.labelMedium.copyWith(color:context.ws.contentPrimary)),
            const SizedBox(height:WsSpace.s200),
            WsButton(label:'Review order',kind:WsButtonKind.primary,fullWidth:true,onPressed:checkout),
          ]),
        ),
    ])),
  );
}

class FoodCheckoutPage extends StatefulWidget{
  final RiderController controller;
  final Json store;
  final List<Json> selected;
  const FoodCheckoutPage({super.key,required this.controller,required this.store,required this.selected});
  @override
  State<FoodCheckoutPage> createState()=>_FoodCheckoutPageState();
}
class _FoodCheckoutPageState extends State<FoodCheckoutPage>{
  late final Place pickup=Place.fromJson(widget.store['pickup']);
  Place? dropoff;
  final name=TextEditingController(),phone=TextEditingController();
  final form=GlobalKey<FormState>();
  late final String checkoutKey=newCheckoutKey('food');
  bool busy=false,contactless=false;
  String? error;
  Json? quote;
  RiderController get c=>widget.controller;
  @override
  void initState(){super.initState();name.text=(c.user?['name']??'').toString();phone.text=(c.user?['phone']??'').toString();}
  Future<void> choose()async{
    final place=await showWsRiderBottomSheet<Place>(context:context,isScrollControlled:true,useSafeArea:true,builder:(_)=>PlaceSearchSheet(geo:configuredGeo(),title:'Order delivery address',initial:dropoff,savedPlaces:c.savedPlaces));
    if(place!=null&&mounted)setState((){dropoff=place;quote=null;error=null;});
  }
  Json payload()=>{
    'store_id':widget.store['id'],'items':[
      for(final item in widget.selected){'item_id':item['id'],'quantity':item['quantity']},
    ],'dropoff':dropoff!.toJson(),
  };
  Future<void> getQuote()async{
    if(busy||dropoff==null)return;
    final selectedPlace=dropoff;
    setState((){busy=true;error=null;quote=null;});
    try{final raw=asJson(await c.api.request('POST','/food/orders/quote',body:payload()));if(mounted&&dropoff==selectedPlace)setState(()=>quote=raw);}
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> order()async{
    if(busy||quote==null||!(form.currentState?.validate()??false))return;
    final q=quote!,currency=(q['currency']??'USD').toString();
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(
      title:const Text('Confirm food order'),content:Text('${widget.store['name']} → ${dropoff!.address}\nServer estimated total: ${money(asInt(q['total_cents']),currency)}. Test order only; no payment processed.'),
      actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Not now')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Place order'))],
    ));
    if(confirmed!=true||!mounted)return;
    setState(()=>busy=true);
    try{
      final raw=asJson(await c.api.request('POST','/food/orders',body:{...payload(),
        'recipient_name':name.text.trim(),if(phone.text.trim().isNotEmpty)'recipient_phone':phone.text.trim(),
        'contactless':contactless,'expected_total_cents':q['total_cents'],
      },extraHeaders:{'Idempotency-Key':checkoutKey}));
      if(!mounted)return;
      final pin=raw['proof_code']?.toString();
      final persisted={...raw}..remove('proof_code');
      final created=FoodOrder(persisted);
      if(created.id.isEmpty)throw const ApiException('Order response did not include an ID.');
      if(pin!=null&&pin.isNotEmpty)await showProofCode(context,pin);
      if(mounted)Navigator.pop(context,created);
    }catch(e){if(mounted)setState(()=>error=e is ApiException&&e.status==null?'Order submission could not be confirmed. Check your orders before creating a new checkout. Retrying this checkout uses the same key.':e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context){
    final d=dropoff,q=quote,currency=(q?['currency']??widget.store['currency']??'USD').toString();
    return Scaffold(appBar:const WsRiderAppBar(title:Text('Review food order')),body:contentWidth(ListView(padding:const EdgeInsets.all(WsSpace.s400),children:[
      WsRiderSectionHeader(eyebrow:'Market / Checkout',title:(widget.store['name']??'Store').toString(),subtitle:'Delivery and menu total confirmed by the server.'),
      const SizedBox(height:WsSpace.s300),
      WsRiderCard(child:Column(children:[
        for(final item in widget.selected)WsRiderListTile(title:Text('${item['quantity']} × ${item['name']}'),trailing:Text(money(asInt(item['price_cents'])*asInt(item['quantity']),currency))),
      ])),
      const SizedBox(height:WsSpace.s300),
      WsRiderMapHero(statusLabel:configuredTiles==null?'SCHEMATIC MAP':'MAP PROVIDER',child:SizedBox(height:230,child:RideMap(
        markers:[RideMarker(id:'store',point:point(pickup),label:pickup.address,kind:RideMarkerKind.pickup),if(d!=null)RideMarker(id:'dropoff',point:point(d),label:d.address,kind:RideMarkerKind.dropoff)],
        route:d==null?[]:[point(pickup),point(d)],simulatedRoute:true,tileConfig:configuredTiles,center:point(pickup),
      ))),
      const SizedBox(height:WsSpace.s300),
      WsRiderCard(child:WsRiderListTile(title:Text(d?.address??'Delivery address'),subtitle:const Text('Choose the recipient location'),leading:const Icon(Icons.location_on_outlined),trailing:const Icon(Icons.chevron_right),onTap:busy?null:choose)),
      const SizedBox(height:WsSpace.s300),
      Form(key:form,child:Column(children:[
        WsRiderFormField(controller:name,decoration:const InputDecoration(labelText:'Recipient name'),validator:(v)=>(v?.trim().isEmpty??true)?'Recipient name required':null),
        const SizedBox(height:WsSpace.s300),
        WsRiderTextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'Recipient phone (optional)')),
        const SizedBox(height:WsSpace.s200),
        Align(alignment:Alignment.centerLeft,child:WsRiderFilterChip(label:const Text('Contactless delivery'),selected:contactless,onSelected:busy?null:(v)=>setState(()=>contactless=v))),
      ])),
      if(error!=null)StatusBanner(message:error!,error:true),
      if(busy)const WsRiderLinearProgress(),
      const SizedBox(height:WsSpace.s400),
      if(q==null)WsButton(label:'Get order quote',kind:WsButtonKind.primary,fullWidth:true,onPressed:busy||d==null?null:getQuote)
      else...[
        WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const WsRiderSectionHeader(eyebrow:'Server / Checkout',title:'Order total'),
          _LedgerMetric(label:'Menu subtotal',cents:asInt(q['subtotal_cents']),currency:currency),
          _LedgerMetric(label:'Delivery fee',cents:asInt(q['delivery_fee_cents']),currency:currency),
          const WsRiderDivider(),
          Text(money(asInt(q['total_cents']),currency),style:WsType.headingMedium.copyWith(color:context.ws.contentAccent,fontWeight:FontWeight.w800)),
          Text('${asDouble(q['distance_km']).toStringAsFixed(1)} km · ${asDouble(q['duration_min']).round()} minutes estimated'),
          const StatusBanner(message:'No real payment processed. Server validates the displayed total again at confirmation.'),
        ])),
        const SizedBox(height:WsSpace.s300),
        WsButton(label:'Place test order',kind:WsButtonKind.primary,fullWidth:true,onPressed:busy?null:order),
        WsRiderTextButton(onPressed:busy?null:getQuote,child:const Text('Refresh quote')),
      ],
    ])));
  }
  @override
  void dispose(){name.dispose();phone.dispose();super.dispose();}
}

class FoodOrderPage extends StatefulWidget{
  final RiderController controller;
  final String orderId;
  final FoodOrder initial;
  const FoodOrderPage({super.key,required this.controller,required this.orderId,required this.initial});
  @override
  State<FoodOrderPage> createState()=>_FoodOrderPageState();
}
class _FoodOrderPageState extends State<FoodOrderPage> with WidgetsBindingObserver{
  late FoodOrder current=widget.initial;
  bool loading=false,busy=false,foreground=true;
  String? error;
  Timer? timer;
  RiderController get c=>widget.controller;
  String get path=>'/food/orders/${Uri.encodeComponent(widget.orderId)}';
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)refresh();});
    timer=Timer.periodic(const Duration(seconds:5),(_){if(mounted&&foreground&&current.active)refresh();});
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){foreground=state==AppLifecycleState.resumed;if(foreground)refresh();}
  Future<void> refresh()async{
    if(loading||busy||c.user==null)return;
    setState(()=>loading=true);
    try{final result=asJson(await c.api.request('GET',path));if(mounted)setState((){current=FoodOrder(result);error=null;});}
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> cancel()async{
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Cancel food order?'),
      content:const Text('Cancellation is available subject to the current merchant and fulfillment status. No payment was processed.'),
      actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Keep order')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Cancel order'))],
    ));
    if(confirmed!=true||!mounted)return;
    setState(()=>busy=true);
    try{final raw=asJson(await c.api.request('POST','$path/cancel',body:{'reason':'Cancelled by customer'}));if(mounted)setState(()=>current=FoodOrder(raw));}
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted){setState(()=>busy=false);refresh();}}
  }
  Future<void> rotate()async{
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Generate new recipient code?'),
      content:const Text('The previous code becomes invalid. Share the new code securely with the recipient.'),
      actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Keep code')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Rotate code'))],
    ));
    if(yes!=true||!mounted)return;
    setState(()=>busy=true);
    try{final raw=asJson(await c.api.request('POST','$path/proof-code'));final pin=raw['proof_code']?.toString();if(pin==null||pin.isEmpty)throw const ApiException('No new recipient code returned.');if(mounted)await showProofCode(context,pin);}
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:WsRiderAppBar(title:const Text('Food order tracking'),actions:[WsRiderIconButton(tooltip:'Refresh order status',onPressed:loading||busy?null:refresh,icon:const Icon(Icons.refresh))]),
    body:c.user==null?const Center(child:Text('Sign in to track your order.')):contentWidth(WsRiderRefresh(onRefresh:refresh,child:ListView(padding:const EdgeInsets.all(WsSpace.s400),children:[
      WsSwitcher(switchKey:'${current.status}/${current.fulfillment}',kind:WsSwitchKind.fadeThrough,child:WsRiderSectionHeader(eyebrow:'Market / Fulfillment',title:foodStatus(current),subtitle:current.store,trailing:WsBadge(label:current.active?'ACTIVE':'ENDED',tone:current.active?WsTone.accent:WsTone.neutral))),
      if(loading||busy)const WsRiderLinearProgress(),
      if(error!=null)StatusBanner(message:error!,error:true),
      const SizedBox(height:WsSpace.s300),
      WsRiderCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        WsRiderListTile(title:Text(Place.fromJson(current.data['dropoff']).address),subtitle:const Text('Delivery address'),leading:const Icon(Icons.location_on_outlined)),
        Text('Recipient: ${current.data['recipient_name']??''}'),
        const WsRiderDivider(),
        for(final item in c.api.items(current.data['items'],'items').map(asJson))WsRiderListTile(title:Text('${item['quantity']} × ${item['name']}'),trailing:Text(money(asInt(item['line_total_cents']),current.currency))),
        _LedgerMetric(label:'Menu subtotal',cents:asInt(current.data['subtotal_cents']),currency:current.currency),
        _LedgerMetric(label:'Delivery fee',cents:asInt(current.data['delivery_fee_cents']),currency:current.currency),
        const WsRiderDivider(),
        Text('Total ${money(current.total,current.currency)}',style:WsType.headingSmall.copyWith(color:context.ws.contentAccent)),
        const StatusBanner(message:'Test order only. No real payment processed.'),
      ])),
      if(current.deliveryId!=null)WsButton(label:'Track courier',kind:WsButtonKind.primary,fullWidth:true,leadingIcon:Icons.local_shipping_outlined,onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>DeliveryDetailPage(controller:c,deliveryId:current.deliveryId!)))),
      if(current.active)WsRiderOutlinedButton.icon(onPressed:busy?null:rotate,icon:const Icon(Icons.key_outlined),label:const Text('Rotate recipient proof code')),
      if(current.cancellable)WsRiderTextButton(onPressed:busy?null:cancel,child:const Text('Cancel order')),
      const SizedBox(height:WsSpace.s300),
      if(current.deliveryId==null&&current.active)const StatusBanner(message:'The merchant must accept, prepare and mark the order ready before a courier job is created.'),
    ]))));
  @override
  void dispose(){timer?.cancel();WidgetsBinding.instance.removeObserver(this);super.dispose();}
}
