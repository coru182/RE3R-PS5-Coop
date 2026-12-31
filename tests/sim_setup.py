# Usage: sim_setup.py listing.txt [weapons|playable]   (listing.txt is what host/list.c prints)
# What the methods of the pretend game return. With "weapons", player 2 already has one and holds L2 and R2. With "playable",
# also what it takes to bring the playable character (tests/sim_playable.lua).
import re
T={};M={}
for l in open(__import__('sys').argv[1]):
    if l[0]=='T':
        a=l.split(' ',3); T.setdefault(l[2:].split(' ',1)[1].split(' : ')[0],int(a[1]))
    elif l[0]=='M' and l[2:5] in('via','off','Sys','hik'):
        m=re.match(r'M ([^(]+\([^#]*?\)) -> .*?#(\d+)',l)
        if m: M.setdefault(m[1],int(m[2]))
t=lambda n:T[n]
o=lambda m,ty:f'{M[m]}:o{t(ty)}'
v=lambda m,n:f'{M[m]}:v{n}'
GO='via.GameObject::'
for l in open(__import__('sys').argv[1]):
    m=re.match(r'M System.Activator::CreateInstance\(System.Type\) -> .*?#(\d+)',l)
    if m: ci=m[1]
L=[f"{ci}:n{t('via.gui.Text')}",o('via.SceneManager::get_CurrentScene()','via.Scene'),o('via.SceneManager::get_MainView()','via.SceneView'),o('via.SceneView::get_PrimaryCamera()','via.Camera'),
 o('via.Component::get_GameObject()','via.GameObject'),f"{M[GO+'create(System.String, via.Folder)']}:d0",f"{M[GO+'get_Components()']}:a{t('via.render.ToneMapping')}",
 o(GO+'createComponent(System.Type)','via.gui.GUI'),f"{M[GO+'getComponent(System.Type)']}:c0",v(GO+'get_Valid()',1),
 o('via.gui.GUI::get_Asset()','via.gui.GUIResourceHolder'),v('via.gui.GUI::get_Ready()',1),o('via.gui.GUI::get_View()','via.gui.View'),
 f"{M['via.gui.TransformObject::addChild(via.gui.PlayObject)']}:h0",f"{M['via.gui.PlayObject::set_Priority(System.UInt16)']}:p0",
 f"{M['via.Scene::findComponents(System.Type)']}:a{t('via.gui.GUI')}"]
L5='System.Collections.Generic.List`1<offline.SurvivorPrefabInfo>'
N='offline.survivor.npc.'
CD='via.hid.GamePad.WrappedArrayContainer_ConnectingDevices'
L+=[f"{M['offline.GameRankSystem::getRankEnemyDamageRate()']}:f1061997773",        # 0.8, as the game keeps it
 o('offline.SurvivorManager::get_PrefabInfoList()',L5),v(L5+'::get_Count()',1),o(L5+'::get_Item(System.Int32)','offline.SurvivorPrefabInfo'),
 v('offline.SurvivorPrefabInfo::get_RoleType()',2),v('offline.PrefabInfo::get_Status()',3),o('offline.SurvivorPrefabInfo::get_GameObject()','via.GameObject'),
 o('offline.SurvivorManager::getInstantiateFolder(offline.SurvivorDefine.RoleType)','via.Folder'),
 v('offline.SurvivorPrefabInfo::get_SurvivorType()',13),o(N+'NpcCondition::get_NpcController()',N+'NpcController'),o(N+'NpcCondition::get_NpcActionOrderer()',N+'NpcActionOrderer'),
 o(N+'NpcCondition::get_Think()',N+'NpcCommonThink'),o(N+'NpcBaseThink::get_BehaviorTree()','via.behaviortree.BehaviorTree'),
 o('via.hid.GamePad::get_ConnectingDevices()',CD),v(CD+'::get_Count()',2),o(CD+'::get_Item(System.Int32)','via.hid.GamePadDevice'),
 v('via.hid.NativeDeviceBase::get_DeviceKind()',1),v('via.hid.NativeDeviceBase::get_DeviceKindDetails()',8),v('via.hid.NativeDeviceBase::get_UniqueId()',29),
 f"{M['via.hid.GamePadDevice::get_AxisL()']}:w0",f"{M['via.hid.GamePadDevice::get_AxisR()']}:w0",
 f"{M['offline.camera.CameraSystem::get_CameraDirection()']}:w0",o('offline.InputSystem::get_ActiveUserDevice()','via.hid.GamePadDevice')]
for c,x in (('SurvivorManager','offline.SurvivorManager'),('InputSystem','offline.InputSystem'),('RayTracingManager','hikako.raytracing.RayTracingManager'),('camera.CameraSystem','offline.camera.CameraSystem')):
    k=f'offline.RopewaySingletonBehaviorRoot`1<{x}>::get_Instance()'; L.append(o(k,x))
L.append(v('via.hid.GamePadDevice::get_Button()',8))
L.append(v('hikako.raytracing.RayTracingManager::get_IsRayTracingOn()',0))
if __import__('sys').argv[2:] in (['weapons'],['playable']):
    S='offline.survivor.SurvivorCondition::'; W='offline.WeaponEquippedPositionUserData'; Q='offline.EquipmentDefine.WeaponType'
    L[-2]=v('via.hid.GamePadDevice::get_Button()',2592)
    L[-1:-1]=[o('offline.EquipmentManager::get_EquippedPositionUserData()',W),o(W+'::getPlayerParam(offline.PlayerDefine.PlayerType)',W+'.PlayerParam'),
     o(S+'get_Equipment()','offline.survivor.Equipment'),o(S+'get_ForbidAimController()','offline.survivor.player.PlayerForbidAimController'),v('offline.survivor.player.PlayerForbidAimController::get_IsForbid()',1),v('offline.InputSystem::isOn(offline.InputDefine.Kind)',1),o(S+'get_HitPointController()','offline.HitPointController'),o(S+'get_JackDominator()','offline.JackDominator'),v(S+'get_IsJackFromEnemy()',1),v('offline.HitPointController::get_DefaultHitPoint()',1200),v('offline.HitPointController::get_CurrentHitPoint()',900),o('offline.survivor.Equipment::getWeapon('+Q+')','offline.implement.Gun'),v(S+'get_EquipWeaponType()',21),
     v([k for k in M if k.endswith('::get_IsEquipWeapon()') and 'NpcCondition' in k or k==S+'get_IsEquipWeapon()'][0],1),o(S+'get_LookAt()',N+'NpcLookAt')]
    L[-1:-1]=[v(k,1) for k in M if k in ('offline.RopewayBehaviorRoot::get_isStarted()',S+'get_isStarted()',N+'NpcCondition::get_isStarted()','offline.RopewayBehaviorSuperRoot::get_isStarted()')]
    U='offline.survivor.SurvivorUserVariablesUpdater'; V='offline.survivor.player.uservar.Accessor_Pl_'; J='offline.ExtraJoint'; A='offline.implement.userdata.ImplementUserData.AttachSetting'
    L[-1:-1]=[o(S+'get_UserVariablesUpdater()',U),o(U+'::get_ActionVariablesHub()',V+'action'),o(U+'::get_CommonVariablesHub()',V+'common'),
     o(S+'get_Motion()','via.motion.Motion'),v('via.motion.Motion::getLayerCount()',2),o('via.motion.Motion::getLayer(System.UInt32)','via.motion.TreeLayer'),
     o('via.motion.TreeLayer::get_HighestWeightMotionNode()','via.motion.MotionNodeCtrl'),o(S+'get_TargetBankController()','offline.survivor.motion.SurvivorTargetBankController'),
     o('offline.implement.Arm::get_AttachSetting()',A),o(A+'::get_Equiped()',J+'.Parameter'),o(A+'::get_Unigue0Equiped()',J+'.Parameter'),
     o('offline.implement.Gun::get_MuzzleJoint()',J),o('via.Transform::getJointByName(System.String)','via.Joint'),
     f"{M[J+'::get_AxisZ()']}:w0",f"{M[J+'::get_Position()']}:w0",f"{M['via.Joint::get_Position()']}:w0"]
    L[-1:-1]=[o('offline.RopewaySingletonBehaviorRoot`1<offline.gamemastering.NpcManager>::get_Instance()','offline.gamemastering.NpcManager')]
    L[-1:-1]=[v('via.gui.GUI::get_RenderOutputID()',1),f"{M['offline.escape.gimmick.action.EsGimmickDoorBase::get_Center()']}:w0"]
    for c in ('EquipmentManager','EnemyManager','SurvivorAssignManager'): L[-1:-1]=[o(f'offline.RopewaySingletonBehaviorRoot`1<offline.{c}>::get_Instance()','offline.'+c)]
if __import__('sys').argv[2:]==['playable']:
    I='offline.survivor.Inventory'; SL='offline.inventory.Slot'; PI='offline.PrefabInfo::'
    for c in ('PlayerManager','gamemastering.InventoryManager'): L[-1:-1]=[o(f'offline.RopewaySingletonBehaviorRoot`1<offline.{c}>::get_Instance()','offline.'+c)]
    L[-1:-1]=[o('offline.RopewaySingletonBehaviorRoot`1<hikako.AdaptiveTriggerManager>::get_Instance()','hikako.AdaptiveTriggerManager'),
     o(PI+'get_Prefab()','via.Prefab'),f"{M['via.Prefab::instantiate(via.vec3, via.Quaternion, via.Folder)']}:d0",o('offline.survivor.SurvivorCondition::get_Inventory()',I),
     o(I+'::getSlot(System.Int32)',SL),v(SL+'::get_Number()',7),v(SL+'::get_MaxNumber()',30),v(I+'::get_CurrentSlotSize()',8),
     o('offline.InputSystem::getInputUnit(offline.InputDefine.PadKind)','offline.InputUnit'),
     o('offline.gamemastering.InventoryManager::get_Inventories()','System.Collections.Generic.List`1<offline.survivor.Inventory>'),
     o('offline.EquipmentManager::get_Equipments()','System.Collections.Generic.List`1<offline.survivor.Equipment>')]
print(','.join(L))
