part of 'main.dart';

Future<void> showEditProfile(BuildContext context,RiderController c)async{
  final name=TextEditingController(text:(c.user?['name']??'').toString()),phone=TextEditingController(text:(c.user?['phone']??'').toString());
  final key=GlobalKey<FormState>();
  final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Edit profile'),content:Form(key:key,child:Column(mainAxisSize:MainAxisSize.min,children:[
    WsRiderFormField(controller:name,decoration:const InputDecoration(labelText:'Name'),validator:(v)=>(v?.trim().length??0)<2?'Enter a name':null),
    const SizedBox(height:10),
    WsRiderFormField(controller:phone,decoration:const InputDecoration(labelText:'Phone'),keyboardType:TextInputType.phone),
  ])),actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),WsRiderFilledButton(onPressed:(){if(key.currentState?.validate()??false)Navigator.pop(ctx,true);},child:const Text('Save'))]));
  final n=name.text.trim(),p=phone.text.trim();name.dispose();phone.dispose();
  if(yes==true){final saved=await c.updateProfile(n,p);if(saved&&context.mounted)showWsRiderToast(context,'Profile updated.');}
}
Future<void> showSavePlace(BuildContext context,RiderController c,Place place)async{
  final label=TextEditingController();
  final key=GlobalKey<FormState>();
  final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Save a place'),content:Form(key:key,child:Column(mainAxisSize:MainAxisSize.min,children:[
    Text(place.address),const SizedBox(height:12),
    WsRiderFormField(controller:label,decoration:const InputDecoration(labelText:'Label (e.g. Home)'),validator:(v)=>(v?.trim().isEmpty??true)?'Enter a label':null),
  ])),actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),WsRiderFilledButton(onPressed:(){if(key.currentState?.validate()??false)Navigator.pop(ctx,true);},child:const Text('Save'))]));
  final value=label.text.trim();label.dispose();
  if(yes==true){final saved=await c.addPlace(value,place);if(saved&&context.mounted)showWsRiderToast(context,'Place saved.');}
}
class SavedPlacesScreen extends StatelessWidget{
  const SavedPlacesScreen({super.key,required this.controller});
  final RiderController controller;
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:WsRiderAppBar(title:const Text('Saved places')),
    body:ListenableBuilder(listenable:controller,builder:(context,_)=>WsRiderRefresh(onRefresh:controller.loadAccountExtras,child:ListView(padding:const EdgeInsets.all(16),children:[
      if(controller.error!=null)StatusBanner(message:controller.error!,error:true),
      if(controller.savedPlaces.isEmpty)const EmptyPanel(icon:Icons.bookmark_outline,title:'No saved places',subtitle:'Save a pickup or destination from the booking screen.'),
      for(final place in controller.savedPlaces)WsRiderCard(child:WsRiderListTile(leading:const Icon(Icons.bookmark_outline),title:Text((place['label']??'').toString()),subtitle:Text((place['address']??'').toString()),trailing:WsRiderIconButton(tooltip:'Remove saved place',icon:const Icon(Icons.delete_outline),onPressed:controller.busy?null:()async{
        final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Remove saved place?'),actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Keep')),WsRiderFilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Remove'))]));
        if(yes==true)await controller.removePlace(place['id'].toString());
      }))),
    ]))),
    floatingActionButton:WsRiderFloatingAction.extended(onPressed:()async{
      final place=await showWsRiderBottomSheet<Place>(context:context,isScrollControlled:true,useSafeArea:true,builder:(_)=>PlaceSearchSheet(geo:configuredGeo(),title:'Add saved place'));
      if(place!=null&&context.mounted)await showSavePlace(context,controller,place);
    },icon:const Icon(Icons.add),label:const Text('Add place')),
  );
}
class SupportTicketsScreen extends StatelessWidget{
  const SupportTicketsScreen({super.key,required this.controller});
  final RiderController controller;
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:WsRiderAppBar(title:const Text('Support requests')),body:ListenableBuilder(listenable:controller,builder:(context,_)=>WsRiderRefresh(onRefresh:controller.loadAccountExtras,child:ListView(padding:const EdgeInsets.all(16),children:[
    if(controller.supportTickets.isEmpty)const EmptyPanel(icon:Icons.support_agent,title:'No support requests',subtitle:'Requests submitted from help and ride safety will appear here.'),
    for(final ticket in controller.supportTickets)WsRiderCard(child:WsRiderExpansionTile(
      title:Text((ticket['subject']??'Support request').toString()),subtitle:Text('${ticket['status']??'open'} • ${displayDate((ticket['created_at']??'').toString())}'),
      children:[Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text((ticket['message']??'').toString()),const SizedBox(height:8),
        Text(ticket['response']?.toString().isNotEmpty==true?'Response: ${ticket['response']}':'Waiting for support response.'),
      ]))]
    )),
  ]))),
  floatingActionButton:WsRiderFloatingAction.extended(onPressed:()=>showSupport(context,controller),icon:const Icon(Icons.add),label:const Text('New request')));
}
Future<void> showSafetyReport(BuildContext context,RiderController c,Ride ride)async{
  final message=TextEditingController();
  final key=GlobalKey<FormState>();
  final yes=await showDialog<bool>(context:context,builder:(ctx)=>WsRiderDialog(title:const Text('Report a safety concern'),content:Form(key:key,child:Column(mainAxisSize:MainAxisSize.min,children:[
    const StatusBanner(message:'This submits a support ticket, not a call to emergency services. If you are in immediate danger, contact local emergency services directly.'),
    const SizedBox(height:10),
    WsRiderFormField(controller:message,maxLines:3,maxLength:1000,decoration:const InputDecoration(labelText:'Describe the concern'),validator:(v)=>(v?.trim().length??0)<5?'Enter more details':null),
  ])),actions:[WsRiderTextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),WsRiderFilledButton(onPressed:(){if(key.currentState?.validate()??false)Navigator.pop(ctx,true);},child:const Text('Submit report'))]));
  final value=message.text.trim();message.dispose();
  if(yes==true){final sent=await c.sendSafetyReport(ride.id,value);if(sent&&context.mounted)showWsRiderToast(context,'Safety concern sent to support.');}
}
class TripChatScreen extends StatefulWidget{
  const TripChatScreen({super.key,required this.controller,required this.ride});
  final RiderController controller;
  final Ride ride;
  @override
  State<TripChatScreen> createState()=>_TripChatScreenState();
}
class _TripChatScreenState extends State<TripChatScreen>{
  final text=TextEditingController();
  List<Json> messages=[];
  Timer? timer;
  bool loading=false,sending=false;
  String? error;
  RiderController get c=>widget.controller;
  @override
  void initState(){super.initState();refresh();timer=Timer.periodic(const Duration(seconds:5),(_)=>refresh());}
  Future<void> refresh()async{
    if(loading)return;
    setState(()=>loading=true);
    try{final latest=await c.api.messages(widget.ride.id);if(mounted)setState((){messages=latest;error=null;});}
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> send()async{
    final value=text.text.trim();
    if(value.isEmpty||sending)return;
    setState(()=>sending=true);
    try{await c.api.sendMessage(widget.ride.id,value);if(mounted){text.clear();await refresh();}}
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>sending=false);}
  }
  @override
  Widget build(BuildContext context){
    final ws=context.ws;
    final sorted=[...messages]..sort((a,b)=>(a['created_at']??'').toString().compareTo((b['created_at']??'').toString()));
    final activeMatches=c.rides.where((r)=>r.id==widget.ride.id).toList();
    final active=(activeMatches.isEmpty?widget.ride:activeMatches.first).active;
    return Scaffold(appBar:WsRiderAppBar(title:const Text('Driver messages'),actions:[WsRiderIconButton(onPressed:refresh,tooltip:'Refresh conversation',icon:const Icon(Icons.refresh))]),
      body:SafeArea(child:Column(children:[
        if(loading)const WsRiderLinearProgress(),
        if(error!=null)Padding(padding:const EdgeInsets.all(8),child:StatusBanner(message:error!,error:true)),
        Expanded(child:ListView(padding:const EdgeInsets.all(16),children:[
          if(sorted.isEmpty)const EmptyPanel(icon:Icons.chat_bubble_outline,title:'No messages yet',subtitle:'Send your assigned driver a pickup detail.'),
          for(final msg in sorted)Align(alignment:msg['sender_id'].toString()==(c.user?['id']).toString()?Alignment.centerRight:Alignment.centerLeft,child:Container(
            margin:const EdgeInsets.symmetric(vertical:4),
            padding:const EdgeInsets.all(12),
            constraints:const BoxConstraints(maxWidth:320),
            decoration:BoxDecoration(borderRadius:BorderRadius.circular(WsRadius.r300),color:msg['sender_id'].toString()==(c.user?['id']).toString()?ws.backgroundTertiary:ws.backgroundSecondary,border:Border.all(color:msg['sender_id'].toString()==(c.user?['id']).toString()?ws.accent:ws.borderOpaque)),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text((msg['text']??'').toString()),const SizedBox(height:5),Text(displayDate((msg['created_at']??'').toString()),style:Theme.of(context).textTheme.labelSmall)]),
          )),
        ])),
        if(active)Padding(padding:const EdgeInsets.all(10),child:Row(children:[
          Expanded(child:WsRiderTextField(controller:text,maxLength:500,decoration:const InputDecoration(labelText:'Message your driver',counterText:''),onSubmitted:(_)=>send())),
          const SizedBox(width:8),
          WsRiderIconButton.filled(onPressed:sending?null:send,tooltip:'Send message',icon:const Icon(Icons.send)),
        ]))else const Padding(padding:EdgeInsets.all(12),child:Text('This trip has ended; messages are read-only.')),
      ])),
    );
  }
  @override
  void dispose(){timer?.cancel();text.dispose();super.dispose();}
}
