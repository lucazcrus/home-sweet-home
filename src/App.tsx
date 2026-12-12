import { useEffect, useMemo, useReducer, useRef, useState } from 'react';
import type { HouseViewer, LightAnchor } from './viewer';
import { DiningLightControl } from './DiningLightControl';
import { HouseHelp } from './HouseHelp';
import { DINING_PENDANT, initialLighting, lightingForRoom, updateLighting, type LightingCommand, type LightingState } from './lighting-simulation';
import { ROOMS, getRoom, type RoomId } from './rooms';
import { englishLabel, materialLabel, VIEW_LABELS } from './labels';
import { allowProjectReplacement, confirmNativeProjectReplacement, exportProject, parseProject, readProject, restoreProject, saveProject, type ProjectModel as Model } from './project-storage';
import { initialMedia, type EchoRoom } from './media-simulation';
import { SpotifyPanel } from './SpotifyPanel';
import { emptySpotifyStatus, requestSpotify, spotifyBridge } from './spotify-connect';
import { useLocalWeather, WEATHER_CITY, WEATHER_SOURCE } from './local-weather';
import { weatherLook } from './weather-look';
import { requestNativeSceneMenu, SceneContextMenu, type SceneMenuAction, type SceneMenuOption, type SceneMenuPoint } from './SceneContextMenu';
import { Box, ChevronDown, ChevronRight, CircleHelp, Cloud, CloudFog, CloudLightning, CloudRain, CloudSun, Copy, Download, Eye, EyeOff, FileUp, Focus, Grid2X2, Home, Layers3, MousePointer2, Move3D, Plus, RotateCw, Save, Snowflake, Sofa, Sun, Moon, Trash2, X } from 'lucide-react';

type ModelObject = Model['objects'][number];
type Furniture = { name:string; icon:string; sx:number; sy:number; sz:number; material:string; category:string };

const palette: Furniture[] = [
  {name:'Sofá 3 lugares',icon:'Sofá',sx:2.25,sy:.9,sz:.82,material:'fabric',category:'Sala'},
  {name:'Poltrona',icon:'Poltrona',sx:.85,sy:.82,sz:.8,material:'fabric',category:'Sala'},
  {name:'Mesa de centro',icon:'Mesa baixa',sx:1.1,sy:.65,sz:.38,material:'wood',category:'Sala'},
  {name:'Rack de TV',icon:'Rack',sx:1.8,sy:.42,sz:.52,material:'wood',category:'Sala'},
  {name:'Cama queen',icon:'Cama',sx:1.6,sy:2.0,sz:.55,material:'linen',category:'Quarto'},
  {name:'Criado-mudo',icon:'Criado',sx:.48,sy:.42,sz:.52,material:'wood',category:'Quarto'},
  {name:'Mesa de jantar 6 lugares',icon:'Mesa',sx:1.8,sy:.95,sz:.76,material:'wood',category:'Jantar'},
  {name:'Cadeira',icon:'Cadeira',sx:.48,sy:.48,sz:.84,material:'wood',category:'Jantar'},
  {name:'Escrivaninha',icon:'Mesa',sx:1.35,sy:.62,sz:.76,material:'wood',category:'Escritório'},
  {name:'Cadeira de escritório',icon:'Cadeira',sx:.58,sy:.58,sz:.95,material:'fabric',category:'Escritório'},
  {name:'Planta',icon:'Planta',sx:.45,sy:.45,sz:.9,material:'green',category:'Decoração'},
  {name:'Aparador',icon:'Aparador',sx:1.35,sy:.4,sz:.82,material:'wood',category:'Decoração'},
];
const colorMap:Record<string,string>={grass:'#819276',floor:'#d9d4c9',woodFloor:'#987557',tile:'#eeeae2',concrete:'#b9b7b1',warmWhite:'#e8e4db',white:'#f6f4ef',glass:'#9dc2c7',black:'#303437',wood:'#9b6d47',stone:'#817565',paver:'#c9c4bb',dark:'#343330',cabinet:'#aa805d',cabinetLight:'#ddd5c9',counter:'#f0eee8',bath:'#d5dddc',green:'#718467',metal:'#494b4b',roof:'#f5f4f0',light:'#fff0d2',fabric:'#8c918d',linen:'#d1c7b7'};
const uid=()=>Math.random().toString(36).slice(2,9);
const macToolbar=(window as Window & {webkit?:{messageHandlers?:{houseToolbar?:{postMessage(state:unknown):void}}}})
  .webkit?.messageHandlers?.houseToolbar;
const nativeRooms=[{id:'all',label:'Entire home'},...ROOMS.map(({id,label})=>({id,label}))];
type ToolbarCommand={action:string;value:string};
type ProjectWindow=Window & {houseProject?:{hasChanges:()=>boolean;save:()=>Promise<boolean>}};
const mainViews = [['3D', '3D'], ['Planta', 'Floor Plan'], ['Entrar', 'Walkthrough']] as const;
const lightModes = [['auto', 'Auto'], ['day', 'Day'], ['night', 'Night']] as const;
const weatherConditions = {
  clear: ['Céu limpo', Sun], partlyCloudy: ['Parcialmente nublado', CloudSun], cloudy: ['Nublado', Cloud],
  fog: ['Neblina', CloudFog], rain: ['Chuva', CloudRain], storm: ['Trovoada', CloudLightning], snow: ['Neve', Snowflake],
} as const;
const weatherTime = new Intl.DateTimeFormat('pt-BR', { timeZone: 'America/Sao_Paulo', day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });
const weatherDate = new Intl.DateTimeFormat('en-US', { timeZone: 'America/Sao_Paulo', month: 'short', day: 'numeric' });

function WeatherStatus({ weather, status, dark }: ReturnType<typeof useLocalWeather> & { dark: boolean }) {
  const { condition } = weatherLook(weather);
  const [label, Icon] = weatherConditions[condition];
  const WeatherIcon = !weather ? Cloud : condition === 'clear' && !weather.isDay ? Moon : Icon;
  const summary = weather ? `${label} · ${Math.round(weather.temperature)} °C${status === 'cached' ? ' · Última leitura' : ''}` :
    status === 'loading' ? 'Buscando clima…' : 'Clima indisponível';
  const details = weather ? `${summary} · ${WEATHER_SOURCE} · ${weatherTime.format(weather.observedAt)} · Vento ${Math.round(weather.windSpeed)} km/h · Rajadas ${Math.round(weather.windGusts)} km/h` : summary;
  return <div className="weather-status" role="status" data-on-dark={dark} title={details} aria-label={`${WEATHER_CITY}, SP · ${summary}`}>
    <time>{weatherDate.format(weather?.observedAt ?? Date.now())}</time>
    <WeatherIcon size={19} aria-hidden="true"/>
    <span>{WEATHER_CITY}, SP</span>
  </div>;
}

export default function App(){
  const host=useRef<HTMLDivElement>(null),engine=useRef<HouseViewer|null>(null);
  const [model,setModel]=useState<Model|null>(null),[selected,setSelected]=useState<string|null>(null),[view,setView]=useState('3D');
  const [modelUnavailable,setModelUnavailable]=useState(false);
  const [rendererUnavailable,setRendererUnavailable]=useState(false);
  const [sceneReady,setSceneReady]=useState(false);
  const [savedProjectUnavailable,setSavedProjectUnavailable]=useState(false);
  const projectDirty=useRef(false),importPending=useRef(false),projectDialog=useRef<HTMLDialogElement>(null);
  const [show,setShow]=useState({walls:true,roof:false,site:true,floor:true}),[category,setCategory]=useState('Sala'),[panel,setPanel]=useState<'objects'|'add'>('objects'),[saved,setSaved]=useState(true),[help,setHelp]=useState(false);
  const [menuPoint,setMenuPoint]=useState<SceneMenuPoint|null>(null);
  const openSceneMenu=useRef<(point:SceneMenuPoint)=>void>(()=>{});
  const roomNavigation=useRef<{focus:(id:RoomId)=>void;restore:()=>boolean}>({focus:()=>{},restore:()=>false});
  const [officeDoorOpen,setOfficeDoorOpen]=useState(false);
  const [media,setMedia]=useState(initialMedia);
  const [audioError,setAudioError]=useState(false);
  const [spotify,setSpotify]=useState(emptySpotifyStatus);
  const [spotifyRoom,setSpotifyRoom]=useState<EchoRoom|null>(null);
  const spotifyAvailable=!!spotifyBridge();
  const echoAction=useRef<(room:EchoRoom)=>boolean>(()=>false);
  echoAction.current=room=>{
    if(!spotify.clientID)return false;
    openSpotify(room);
    return true;
  };
  const [navigationTool,setNavigationTool]=useState<'orbit'|'pan'>('orbit');
  const [room,setRoom]=useState<RoomId>('all');
  const [cutWalls,setCutWalls]=useState(true),[presentation,setPresentation]=useState(true);
  const overview=useRef<{view:string;show:typeof show;cutWalls:boolean}|null>(null);
  const [lightState, dispatchLighting] = useReducer(updateLighting, initialLighting);
  const [followWeather, setFollowWeather] = useState(true);
  const weatherState = useLocalWeather();
  const { weather } = weatherState;
  const lightPreset = followWeather ? 'auto' : lightState.preset;
  const ambient = weather?.isDay === false ? 'night' : 'day';
  const lighting = useMemo<LightingState>(() => followWeather ? { ...lightState, preset: ambient, ambientMode: ambient } : lightState,
    [lightState, followWeather, ambient]);
  const [diningAnchor, setDiningAnchor] = useState<LightAnchor|null>(null);
  const [diningOpen, setDiningOpen] = useState(false);
  const openSpotify = (target: EchoRoom) => {
    setHelp(false);
    setDiningOpen(false);
    setSpotifyRoom(target);
  };
  const toggleHelp = () => {
    if (spotifyRoom) return;
    setDiningOpen(false);
    setHelp(previous => !previous);
  };
  const toggleDining = (open: boolean) => {
    if (open) setHelp(false);
    setDiningOpen(open);
  };
  const living = room === 'living';
  const echoRoom = room === 'living' || room === 'office' || room === 'kitchen' ? room : undefined;
  const hasTv = living && view !== 'Planta';
  const hasEcho = !!echoRoom && view !== 'Planta';
  const hasSpotify = hasEcho && spotifyAvailable;
  const hasOfficeDoor = room === 'office' || room === 'officeBath';
  const { dinner, night: evening, level: diningLevel } = lightingForRoom(lighting, living);
  const sendLighting = (command: LightingCommand) => {
    if (command.type === 'apply-preset') {
      if (command.preset === 'dinner' && followWeather) dispatchLighting({ type: 'apply-preset', preset: ambient });
      setFollowWeather(false);
    }
    dispatchLighting(command);
  };
  const goToView=(next:string)=>{
    if(next==='Frente'||next==='Piscina'){overview.current=null;setRoom('all');}
    setView(next);
    setShow(previous=>({...previous,roof:['Frente','Piscina','Entrar'].includes(next)}));
  };
  const chooseLight = (mode: typeof lightModes[number][0] | 'dinner') => {
    if (mode === 'auto') setFollowWeather(true);
    else sendLighting({type:'apply-preset',preset:mode});
  };
  const fullWalls = view === 'Entrar';
  const canLowerWalls = !fullWalls && !['Frente','Piscina'].includes(view) && !['facade','garage','pool'].includes(room);
  const displayOptions: SceneMenuOption[] = [
    {action:'walls', title:'Show Walls', checked:fullWalls||show.walls, disabled:fullWalls},
    {action:'cutWalls', title:'Lower Walls', checked:canLowerWalls&&show.walls&&cutWalls, disabled:!canLowerWalls},
    {action:'roof', title:'Show Roof and Ceilings', checked:fullWalls||show.roof, disabled:fullWalls},
    {action:'floor', title:'Show Floors', checked:show.floor},
    {action:'site', title:'Show Site', checked:show.site},
  ];
  const chooseSceneOption = (action: SceneMenuAction) => {
    if (action === 'editor') {
      setPresentation(previous=>!previous);
    } else if (action === 'cutWalls') {
      setCutWalls(show.walls ? !cutWalls : true);
      setShow(previous=>({...previous,walls:true}));
    } else {
      setShow(previous=>({...previous,[action]:!previous[action]}));
    }
  };
  openSceneMenu.current = point => {
    const nativeMenu = requestNativeSceneMenu(point, displayOptions);
    if (!nativeMenu) { setMenuPoint(point); return; }
    void nativeMenu.then(action=>{ if(action)chooseSceneOption(action); }).catch(()=>setMenuPoint(point));
  };
  const current=useRef<Model|null>(null); current.current=model;
  useEffect(()=>{
    if(!spotifyAvailable)return;
    let mounted=true;
    void requestSpotify<typeof emptySpotifyStatus>({action:'status'}).then(status=>{
      if(mounted)setSpotify(status);
    }).catch(error=>console.warn('Could not read the Spotify connection.',error));
    return()=>{mounted=false;};
  },[spotifyAvailable]);
  useEffect(()=>{
    let mounted=true;
    async function load(){
      try {
        let savedProjectError=false;
        const [base,savedModel]=await Promise.all([
          fetch('/casa-modelo.json').then(async response=>{
            if(!response.ok)throw new Error(`Could not load the home model (${response.status}).`);
            return parseProject(await response.text());
          }),
          readProject().catch(error=>{
            console.warn('Could not read the saved project.',error);
            savedProjectError=true;
            return null;
          }),
        ]);
        if(!mounted)return;
        setModel(restoreProject(base,savedModel));
        if(savedProjectError){
          setSavedProjectUnavailable(true);
          alert('Couldn’t reopen the saved project.\nThe default home was opened. Use Export JSON to keep a separate copy.');
        }
      } catch(error) {
        console.error('Could not load the bundled home.',error);
        if(mounted)setModelUnavailable(true);
      }
    }
    void load();
    return()=>{mounted=false;};
  },[]);
  const write=(next:Model)=>{current.current=next;projectDirty.current=true;setModel(next);setSaved(false);};
  const furniture=model?.objects.filter(o=>o.furniture)||[];
  const grouped=useMemo(()=>{const m=new Map<string,ModelObject[]>();model?.objects.forEach(o=>{const k=o.group||'Casa';m.set(k,[...(m.get(k)||[]),o]);});return [...m.entries()];},[model]);

  const loaded=!!model;
  const viewerOptions=useRef({view,show,cutWalls,lighting,selected,room,officeDoorOpen,navigationTool,weather});viewerOptions.current={view,show,cutWalls,lighting,selected,room,officeDoorOpen,navigationTool,weather};
  useEffect(()=>{
    if(!loaded)return;
    let viewer:HouseViewer|undefined;
    let mounted=true,setup:number|undefined;
    const failed=(error:unknown)=>{
      if(!mounted)return;
      console.error('Could not start the 3D viewer.',error);
      setRendererUnavailable(true);
      viewer?.dispose();
      if(engine.current===viewer)engine.current=null;
      viewer=undefined;
    };
    void import('./viewer').then(({HouseViewer})=>{
      if(!mounted)return;
      setup=requestAnimationFrame(()=>{
        if(!host.current||!current.current)return;
        const initial=viewerOptions.current;
        try{
          viewer=new HouseViewer(host.current,current.current,{
            view:initial.view,display:initial.show,cutWalls:initial.cutWalls,lighting:initial.lighting,room:initial.room,
            officeDoorOpen:initial.officeDoorOpen,onSelect:setSelected,onDiningAnchor:setDiningAnchor,
            onDiningToggle:on=>dispatchLighting({type:'set-light-level',id:DINING_PENDANT,level:on?100:0}),
            onMediaChange:setMedia,onAudioError:setAudioError,
            onEcho:room=>echoAction.current(room),onContextMenu:point=>openSceneMenu.current(point),
            onRoomFocus:id=>roomNavigation.current.focus(id),onRoomRestore:()=>roomNavigation.current.restore(),
            onReady:()=>{if(mounted)setSceneReady(true);},onStartupError:failed,
          });
          viewer.setWeather(initial.weather);viewer.setSelected(initial.selected);viewer.setNavigationTool(initial.navigationTool);
          engine.current=viewer;
        }catch(error){failed(error);}
      });
    },failed);
    return()=>{
      mounted=false;
      if(setup!==undefined)cancelAnimationFrame(setup);
      viewer?.dispose();
      if(engine.current===viewer)engine.current=null;
    };
  },[loaded]);
  useEffect(()=>{if(model)engine.current?.syncModel(model);},[model]);
  useEffect(()=>{engine.current?.setDisplay(show,cutWalls);},[show,cutWalls]);
  useEffect(()=>{engine.current?.setView(view);},[view]);
  useEffect(()=>{engine.current?.setRoom(room);},[room]);
  const returnToHouse=()=>{
    if(room==='all')return false;
    const previous=overview.current;
    overview.current=null;
    setRoom('all');
    setSelected(null);
    if(previous){
      setView(previous.view);
      setShow(previous.show);
      setCutWalls(previous.cutWalls);
    }
    return true;
  };
  const isolateRoom=(id:RoomId)=>{
    if(id==='all'){returnToHouse();return;}
    if(id===room){engine.current?.frame();return;}
    if(room==='all')overview.current={view,show,cutWalls};
    setRoom(id);
    setSelected(null);
    if(view!=='Entrar'&&view!=='Planta')setView('3D');
    setShow(previous=>({...previous,walls:true,roof:view==='Entrar'||['facade','garage','pool'].includes(id)}));
  };
  roomNavigation.current={focus:isolateRoom,restore:()=>!menuPoint&&!spotifyRoom&&returnToHouse()};
  useEffect(()=>{engine.current?.setLighting(lighting);},[lighting]);
  useEffect(()=>{engine.current?.setWeather(weather);},[weather]);
  useEffect(()=>{setDiningOpen(false);},[room,view]);
  useEffect(()=>{engine.current?.setSelected(selected);},[selected]);
  useEffect(()=>{engine.current?.setNavigationTool(navigationTool);},[navigationTool]);
  useEffect(()=>{engine.current?.setOfficeDoorOpen(officeDoorOpen);},[officeDoorOpen]);

  const addFurniture=(item:Furniture)=>{if(!model)return;const bounds=getRoom(room)?.bounds;const obj:ModelObject={id:uid(),name:item.name,x:bounds?(bounds.x1+bounds.x2)/2:8,y:bounds?(bounds.z1+bounds.z2)/2:16,z:item.sz/2,sx:item.sx,sy:item.sy,sz:item.sz,material:item.material,group:item.category,furniture:true,rotation:0};write({...model,objects:[...model.objects,obj]});setSelected(obj.id!);setPanel('objects');};
  const updateSelected=(key:keyof ModelObject,value:number|string)=>{if(!model||!selected)return;write({...model,objects:model.objects.map(o=>o.id===selected?{...o,[key]:value,...(key==='sz'?{z:Number(value)/2}:{})}:o)});};
  const removeSelected=()=>{if(!model||!selected)return;write({...model,objects:model.objects.filter(o=>o.id!==selected)});setSelected(null);};
  const selectedObj=model?.objects.find(o=>o.id===selected);
  const rotate=(amount:number)=>selectedObj&&updateSelected('rotation',(selectedObj.rotation||0)+amount);
  const save=async():Promise<boolean>=>{
    const project=current.current;
    if(!project)return false;
    if(savedProjectUnavailable){
      alert('Couldn’t reopen the saved project.\nUse Export JSON to save these changes in a separate file.');
      return false;
    }
    try {
      await saveProject(project);
      if(current.current!==project)return false;
      projectDirty.current=false;
      setSaved(true);
      return true;
    } catch {
      alert('Couldn’t save the project.\nTry saving again or use File > Export Project to keep a copy.');
      return false;
    }
  };
  const nativeSave=useRef(save);
  nativeSave.current=save;
  useEffect(()=>{
    if(!macToolbar)return;
    const projectWindow=window as ProjectWindow;
    const controls={hasChanges:()=>projectDirty.current,save:()=>nativeSave.current()};
    projectWindow.houseProject=controls;
    return()=>{if(projectWindow.houseProject===controls)delete projectWindow.houseProject;};
  },[]);
  useEffect(()=>{
    if(macToolbar||saved)return;
    const leave=(event:BeforeUnloadEvent)=>{
      if(!projectDirty.current)return;
      event.preventDefault();
      event.returnValue=true;
    };
    window.addEventListener('beforeunload',leave);
    return()=>window.removeEventListener('beforeunload',leave);
  },[saved]);
  const download=async()=>{
    if(!model)return;
    try {
      await exportProject(model);
    } catch {
      alert('Couldn’t export the project.\nTry exporting to a folder you can write to.');
    }
  };
  const confirmBrowserReplace=async()=>{
    const dialog=projectDialog.current;
    if(!dialog||dialog.open)return false;
    dialog.returnValue='cancel';
    const choice=await new Promise<string>(resolve=>{
      dialog.showModal();
      dialog.addEventListener('close',()=>resolve(dialog.returnValue),{once:true});
    });
    return allowProjectReplacement(choice,save);
  };
  const importProject=async(text:string)=>{
    if(importPending.current)return;
    let incoming:Model;
    try {
      incoming=parseProject(text);
    } catch {
      alert('Couldn’t open this project.\nChoose a JSON file exported from Home Sweet Home.');
      return;
    }
    const original=current.current;
    importPending.current=true;
    try {
      if(projectDirty.current&&!(await (confirmNativeProjectReplacement()??confirmBrowserReplace())))return;
      if(current.current!==original)return;
      write(incoming);
      setSelected(null);
    } catch {
      alert('Couldn’t open this project.\nYour current changes are still open.');
    } finally {
      importPending.current=false;
    }
  };
  const loadFile=(file?:File)=>{if(file)void file.text().then(importProject).catch(()=>alert('Couldn’t read the project file.\nCheck that the file is available and try opening it again.'));};
  const toolbarAction=useRef<(command:ToolbarCommand)=>void>(()=>{});
  toolbarAction.current=({action,value})=>{
    switch(action){
      case 'room': if(nativeRooms.some(room=>room.id===value))isolateRoom(value as RoomId); break;
      case 'view': if(Object.hasOwn(VIEW_LABELS,value))goToView(value); break;
      case 'light': if(value==='auto'||value==='day'||value==='night'||value==='dinner')chooseLight(value); break;
      case 'camera':
        if(value==='fit')engine.current?.frame();
        if(value==='zoomIn')engine.current?.zoom(.86);
        if(value==='zoomOut')engine.current?.zoom(1.16);
        if(value==='orbit'||value==='pan')setNavigationTool(value);
        break;
      case 'device':
        if(value==='tv'&&hasTv)engine.current?.activateDevice('tv');
        if(value==='echo'&&hasEcho&&echoRoom)engine.current?.activateDevice(echoRoom);
        break;
      case 'office-door': if(hasOfficeDoor)setOfficeDoorOpen(previous=>!previous); break;
      case 'spotify': if(hasSpotify&&echoRoom)openSpotify(echoRoom); break;
      case 'save': void save(); break;
      case 'export': void download(); break;
      case 'import': void importProject(value); break;
      case 'editor': setPresentation(previous=>!previous); break;
      case 'help': toggleHelp(); break;
    }
  };
  useEffect(()=>{
    if(!macToolbar)return;
    const receive=(event:Event)=>toolbarAction.current((event as CustomEvent<ToolbarCommand>).detail);
    window.addEventListener('house-toolbar',receive);
    return()=>window.removeEventListener('house-toolbar',receive);
  },[]);
  useEffect(()=>{
    macToolbar?.postMessage({rooms:nativeRooms,room,view,light:lightPreset==='dinner'&&!living?lightState.ambientMode:lightPreset,
      editor:!presentation,saved,ready:sceneReady,projectReady:loaded,hasTv,hasEcho,hasOfficeDoor,officeDoorOpen,hasSpotify,navigationTool});
  },[room,view,lightPreset,lightState.ambientMode,living,presentation,saved,loaded,sceneReady,hasTv,hasEcho,hasOfficeDoor,officeDoorOpen,hasSpotify,navigationTool]);
  const duplicate=()=>{if(!selectedObj||!model)return;const obj={...selectedObj,id:uid(),name:`${selectedObj.name} copy`,x:selectedObj.x+.45,y:selectedObj.y+.45};write({...model,objects:[...model.objects,obj]});setSelected(obj.id!);};
  return <main className={`app-shell ${presentation?'presentation':''}${macToolbar?' mac-native':''}`}>
    {!macToolbar&&!presentation&&<header className="topbar">
      <div className="brand"><span className="brand-mark"><Home size={17}/></span><span>HOME<span className="brand-light"> / STUDIO</span></span></div>
      <span className="crumb">Indaiatuba <ChevronRight size={13}/> <b>Home · courtyard, facade and interiors</b></span>
      <div className="top-actions">
        <span className={`save-state ${saved?'':'unsaved'}`}><i/>{saved?'Saved':'Unsaved changes'}</span>
        <button className="button primary" onClick={save}><Save size={15}/> Save</button>
        <button className="icon-btn" aria-label="Help" aria-expanded={help} aria-controls={help ? 'house-help' : undefined} onClick={toggleHelp}><CircleHelp size={17}/></button>
        <button className="icon-btn" aria-label="Close editor" onClick={()=>setPresentation(true)}><X size={17}/></button>
      </div>
    </header>}
    <section className="workspace"><aside className="left-rail"><button className={`rail-btn ${panel==='objects'?'active':''}`} onClick={()=>setPanel('objects')} title="Structure"><Layers3 size={18}/></button><button className={`rail-btn ${panel==='add'?'active':''}`} onClick={()=>setPanel('add')} title="Add furniture"><Plus size={19}/></button><div className="rail-spacer"/><button className="rail-btn" title="Settings"><Grid2X2 size={17}/></button></aside>
      <aside className="sidebar">{panel==='objects'?<><div className="panel-heading"><div><span className="eyebrow">PROJECT</span><h1>Home</h1></div><button className="subtle-icon"><ChevronDown size={16}/></button></div><div className="searchbox"><span>⌕</span><input placeholder="Search project"/></div><div className="section-head"><span>STRUCTURE</span><span className="muted">{model?.objects.length||0}</span></div><div className="tree-list"><div className="tree-row section-row"><ChevronDown size={14}/><Home size={15}/><span>Home</span></div>{grouped.map(([group,items])=><div key={group} className="group-block"><div className="tree-row group-row"><ChevronDown size={13}/><Box size={14}/><span>{englishLabel(group)}</span><small>{items.length}</small></div>{items.map((obj,i)=><button key={obj.id||`${group}-${i}`} onClick={()=>obj.furniture&&setSelected(obj.id||null)} className={`tree-row object-row ${selected===obj.id?'chosen':''}`}><span className="tree-indent"/><span className={`object-dot ${obj.furniture?'furniture-dot':''}`}/><span>{englishLabel(obj.name)}</span>{obj.furniture&&<span className="visibility"><Eye size={13}/></span>}</button>)}</div>)}</div><div className="sidebar-bottom"><div className="tip"><MousePointer2 size={15}/><span>Click to select. Adjust the position using the inspector fields.</span></div></div></>:<><div className="panel-heading"><div><span className="eyebrow">LIBRARY</span><h1>Add furniture</h1></div><button className="subtle-icon" onClick={()=>setPanel('objects')}><X size={16}/></button></div><p className="panel-description">Choose an object to add to the home. Then adjust its position and dimensions in the inspector.</p><div className="category-tabs">{['Sala','Quarto','Jantar','Escritório','Decoração'].map(c=><button key={c} className={category===c?'selected':''} onClick={()=>setCategory(c)}>{englishLabel(c)}</button>)}</div><div className="library-grid">{palette.filter(p=>p.category===category).map(item=><button key={item.name} className="library-card" onClick={()=>addFurniture(item)}><div className="furniture-illustration"><Sofa size={25} strokeWidth={1.2}/></div><span>{englishLabel(item.name)}</span><small>{item.sx.toFixed(2)} × {item.sy.toFixed(2)} m</small></button>)}</div><div className="sidebar-bottom"><div className="tip"><Focus size={15}/><span>Explore your decor with 3D furniture, adjustable materials and dimensions.</span></div></div></>}</aside>
      <section className="viewport-area">
        <div className="canvas">
          <div className="three-host" ref={host}/>
          <span className="room-announcement" role="status">{room==='all'?'Entire home':`${getRoom(room)?.label} isolated`}</span>
          {!sceneReady&&<div className="scene-startup">
            <Home size={34} strokeWidth={1.5} aria-hidden="true"/>
            <strong>Home Sweet Home</strong>
            {modelUnavailable||rendererUnavailable
              ? <p role="alert">{modelUnavailable?'The home model couldn’t load.':'The 3D view couldn’t start.'} Try reopening Home Sweet Home.</p>
              : <div className="scene-startup-progress"><span role="status">Preparing your home…</span><progress aria-label="Preparing the 3D view"/></div>}
          </div>}
          {living&&view!=='Planta'&&diningAnchor&&<DiningLightControl anchor={diningAnchor} level={diningLevel} open={diningOpen&&!help&&!spotifyRoom} onOpenChange={toggleDining} send={sendLighting}/>}
          {!macToolbar&&sceneReady&&<div className="scene-toolbar">
            <div className="scene-segments" role="group" aria-label="House view">
              {mainViews.map(([id,label])=><button key={id} type="button" aria-pressed={view===id} onClick={()=>goToView(id)}>{label}</button>)}
            </div>
            <div className="scene-segments" role="group" aria-label="Home lighting">
              {lightModes.map(([id,label])=><button key={id} type="button" aria-pressed={lightPreset===id} onClick={()=>chooseLight(id)}>{label}</button>)}
            </div>
          </div>}
          {sceneReady&&<WeatherStatus {...weatherState} dark={evening||((room!=='all'||!show.site)&&['3D','Planta'].includes(view))}/>}
        </div>
        {!macToolbar&&!presentation&&<div className="bottom-bar">
          <div className="bottom-actions">
            <button onClick={()=>document.getElementById('project-file')?.click()}><FileUp size={15}/> Open project</button>
            <input id="project-file" type="file" accept="application/json,.json" hidden onChange={e=>{loadFile(e.currentTarget.files?.[0]);e.currentTarget.value='';}}/>
            <button onClick={download}><Download size={15}/> Export JSON</button>
          </div>
        </div>}
      </section>
      <aside className="inspector"><div className="inspector-head"><div><span className="eyebrow">INSPECTOR</span><h2>{selectedObj?englishLabel(selectedObj.name):'Scene'}</h2></div>{selectedObj&&<button className="subtle-icon" onClick={()=>setSelected(null)}><X size={16}/></button>}</div>{selectedObj?<><div className="selected-preview"><div className="preview-cube"><Box size={30}/></div><div><strong>{englishLabel(selectedObj.group)}</strong><small>3D object · furniture</small></div><button className="subtle-icon" onClick={duplicate} title="Duplicate"><Copy size={15}/></button></div><div className="inspector-section"><div className="section-head"><span>TRANSFORM</span><button className="subtle-icon" title="Rotate 90°" onClick={()=>rotate(90)}><RotateCw size={14}/></button></div>{([['Position X','x'],['Position Y','y'],['Width','sx'],['Depth','sy'],['Height','sz']] as [string,keyof ModelObject][]).map(([label,key])=><label className="field-row" key={key}><span>{label}</span><div className="number-field"><input type="number" step="0.05" value={Number(selectedObj[key]||0).toFixed(2)} onChange={e=>updateSelected(key,Math.max(0,Number(e.target.value)))}/><small>{key==='x'||key==='y'?'m':'m'}</small></div></label>)}<label className="field-row"><span>Rotation</span><div className="number-field"><input type="number" step="15" value={selectedObj.rotation||0} onChange={e=>updateSelected('rotation',Number(e.target.value))}/><small>°</small></div></label></div><div className="inspector-section"><div className="section-head"><span>APPEARANCE</span></div><label className="field-row"><span>Material</span><span className="material-chip"><i style={{background:colorMap[selectedObj.material]||'#aaa'}}/>{materialLabel(selectedObj.material)}</span></label></div><div className="inspector-footer"><button className="button danger" onClick={removeSelected}><Trash2 size={15}/> Remove furniture</button></div></>:<><div className="empty-inspector"><div className="empty-glyph"><Move3D size={28}/></div><strong>Select furniture</strong><span>Select furniture in the scene or add an item from the library to edit its position and dimensions.</span><button className="button" onClick={()=>setPanel('add')}><Plus size={15}/> Add furniture</button></div><div className="inspector-section scene-options">
        <div className="section-head"><span>VIEW</span></div>
        <label className="field-row">View <select value={view} onChange={e=>goToView(e.target.value)}>
          {Object.entries(VIEW_LABELS).map(([key,label])=><option key={key} value={key}>{label}</option>)}
        </select></label>
        <label className="field-row">Room <select value={room} onChange={e=>isolateRoom(e.target.value as RoomId)}>
          {nativeRooms.map(({id,label})=><option key={id} value={id}>{label}</option>)}
        </select></label>
        <label className="field-row">Drag to <select value={navigationTool} onChange={e=>setNavigationTool(e.target.value as 'orbit'|'pan')}>
          <option value="orbit">Orbit</option><option value="pan">Pan</option>
        </select></label>
        {living&&<button className="visibility-row" aria-pressed={dinner} onClick={()=>chooseLight('dinner')}>Dinner lighting</button>}
      </div>
      <div className="inspector-section scene-options">
        <div className="section-head"><span>DISPLAY</span></div>
        {displayOptions.map(({action,title,checked,disabled})=>
          <button className="visibility-row" key={action} disabled={disabled} aria-pressed={checked} onClick={()=>chooseSceneOption(action)}>
            <span>{title}</span>{checked?<Eye size={15}/>:<EyeOff size={15}/>}
          </button>)}
      </div>
      {(hasOfficeDoor||hasTv||hasEcho)&&<div className="inspector-section scene-options">
        <div className="section-head"><span>ROOM CONTROLS</span></div>
        {hasOfficeDoor&&<button className="visibility-row" onClick={()=>setOfficeDoorOpen(!officeDoorOpen)}>{officeDoorOpen?'Close hidden door':'Open hidden door'}</button>}
        {hasTv&&<button className="visibility-row" onClick={()=>engine.current?.activateDevice('tv')}>{media.tvSince===null?'Turn TV on':'Turn TV off'}</button>}
        {hasEcho&&echoRoom&&<button className="visibility-row" onClick={()=>engine.current?.activateDevice(echoRoom)}>{echoRoom==='kitchen'?'Echo Show':'Echo Dot'}{media.echoes[echoRoom]!==undefined?' · responding':''}</button>}
        {hasSpotify&&echoRoom&&<button className="visibility-row" onClick={()=>openSpotify(echoRoom)}>Spotify Connect</button>}
        {audioError&&hasEcho&&<p className="panel-description" role="status">Audio unavailable</p>}
      </div>}</>}</aside>
    </section>
    {!macToolbar&&<dialog ref={projectDialog} aria-labelledby="project-changes-title"
      style={{border:'1px solid #deded6',borderRadius:12,maxWidth:400,padding:24,color:'inherit'}}>
      <h2 id="project-changes-title" style={{margin:'0 0 10px',fontSize:18}}>Save changes to this project?</h2>
      <p style={{margin:'0 0 20px'}}>You have unsaved changes. Save them before opening another project.</p>
      <form method="dialog" style={{display:'flex',justifyContent:'flex-end',gap:8}}>
        <button className="button" value="cancel">Cancel</button>
        <button className="button" value="discard">Discard Changes</button>
        <button className="button primary" value="save" autoFocus>Save</button>
      </form>
    </dialog>}
    {menuPoint&&<SceneContextMenu point={menuPoint}
      options={macToolbar ? displayOptions : [...displayOptions,{action:'editor',title:presentation?'Show Editor':'Hide Editor'}]}
      onChoose={action=>{chooseSceneOption(action);setMenuPoint(null);}} onDismiss={()=>setMenuPoint(null)}/>}
    {spotifyRoom&&<SpotifyPanel key={spotifyRoom} room={spotifyRoom} status={spotify} onStatus={setSpotify} onClose={()=>setSpotifyRoom(null)}/>}
    {help&&!spotifyRoom&&<HouseHelp onClose={()=>setHelp(false)}/>}
  </main>;
}
