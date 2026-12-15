#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p src/nima/tv/classic res/xml res/drawable assets out classes dex homeclasses homedex
cat > AndroidManifest.xml <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="nima.tv.classic" android:versionCode="13" android:versionName="1.3">
 <uses-sdk android:minSdkVersion="22" android:targetSdkVersion="22"/>
 <uses-permission android:name="android.permission.WRITE_SECURE_SETTINGS"/>
 <uses-permission android:name="android.permission.INTERNET"/>
 <application android:label="Nima TV Classic" android:icon="@drawable/icon" android:theme="@android:style/Theme.Material.NoActionBar.Fullscreen" android:allowBackup="false">
  <activity android:name=".Home" android:exported="true" android:screenOrientation="landscape" android:launchMode="singleTask" android:configChanges="orientation|screenSize|screenLayout|keyboardHidden">
   <intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.HOME"/><category android:name="android.intent.category.DEFAULT"/></intent-filter>
   <intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LEANBACK_LAUNCHER"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>
  </activity>
  <service android:name=".HomeBridge" android:label="Nima TV Home and profiles" android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE" android:exported="true">
   <intent-filter><action android:name="android.accessibilityservice.AccessibilityService"/></intent-filter>
   <meta-data android:name="android.accessibilityservice" android:resource="@xml/bridge"/>
  </service>
 </application>
</manifest>
EOF
cat > res/xml/bridge.xml <<'EOF'
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android" android:accessibilityEventTypes="typeWindowStateChanged" android:accessibilityFeedbackType="feedbackGeneric" android:notificationTimeout="100" android:canRetrieveWindowContent="false"/>
EOF
cat > res/drawable/icon.xml <<'EOF'
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle"><solid android:color="#274858"/><corners android:radius="12dp"/></shape>
EOF
cat > src/nima/tv/classic/Frame.java <<'EOF'
package nima.tv.classic;
import android.content.*;
import android.graphics.Point;
import android.os.IBinder;
import android.view.*;
import java.lang.reflect.*;
final class Frame {
 static String error="";
 static int lastW=-1,lastH=-1,lastP=-1;
 static android.content.SharedPreferences prefs(Context c){return c.getSharedPreferences("nima",0);}
 static int size(Context c,String pkg){return prefs(c).getInt("scale:"+pkg,prefs(c).getInt("scale:global",100));}
 static boolean apply(Context c,int pct){
  pct=Math.max(60,Math.min(100,pct));
  try{
   WindowManager wm=(WindowManager)c.getSystemService(Context.WINDOW_SERVICE);
   Point d=new Point(); wm.getDefaultDisplay().getRealSize(d);
   if(d.x==lastW && d.y==lastH && pct==lastP)return true;
   int x=Math.round(d.x*(100-pct)/200f),y=Math.round(d.y*(100-pct)/200f);
   Class<?> sm=Class.forName("android.os.ServiceManager");
   IBinder b=(IBinder)sm.getMethod("getService",String.class).invoke(null,"window");
   Class<?> stub=Class.forName("android.view.IWindowManager$Stub");
   Object svc=stub.getMethod("asInterface",IBinder.class).invoke(null,b);
   Class.forName("android.view.IWindowManager").getMethod("setOverscan",int.class,int.class,int.class,int.class,int.class).invoke(svc,0,x,y,x,y);
   lastW=d.x;lastH=d.y;lastP=pct;error="";return true;
  }catch(Throwable e){Throwable t=e.getCause();error=String.valueOf(t==null?e:t);return false;}
 }
}
EOF
cat > src/nima/tv/classic/HomeBridge.java <<'EOF'
package nima.tv.classic;
import android.accessibilityservice.AccessibilityService;
import android.view.accessibility.AccessibilityEvent;
import android.content.*;
import android.os.SystemClock;
public class HomeBridge extends AccessibilityService {
 private long lastHome=0;
 @Override public void onAccessibilityEvent(AccessibilityEvent e){
  if(e.getEventType()!=AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED || e.getPackageName()==null)return;
  String p=e.getPackageName().toString(), cl=String.valueOf(e.getClassName());
  if(p.equals("com.amazon.tv.launcher") && cl.contains("HomeActivity") && Frame.prefs(this).getBoolean("redirect",false)){
   long now=SystemClock.elapsedRealtime();
   if(now-lastHome>1200){lastHome=now;try{startActivity(new Intent(this,Home.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK|Intent.FLAG_ACTIVITY_CLEAR_TOP));}catch(Exception ignored){}}
   return;
  }
  if(!p.equals("com.android.systemui") && !p.equals("android") && !p.equals("com.amazon.tv.launcher") && (p.equals(getPackageName()) || getPackageManager().getLaunchIntentForPackage(p)!=null || getPackageManager().getLeanbackLaunchIntentForPackage(p)!=null)){
   Frame.apply(this,Frame.size(this,p));
  }
 }
 @Override public void onInterrupt(){}
}
EOF
cat > src/nima/tv/classic/LocalAdb.java <<'EOF'
package nima.tv.classic;
import android.content.Context;
import android.util.Base64;
import java.io.*;
import java.net.*;
import java.nio.*;
import java.security.*;
import java.security.interfaces.*;
import java.security.spec.*;
import java.math.BigInteger;
import javax.crypto.Cipher;
final class LocalAdb implements Closeable {
 static final int CNXN=0x4e584e43,AUTH=0x48545541,OPEN=0x4e45504f,OKAY=0x59414b4f,WRTE=0x45545257,CLSE=0x45534c43;
 Socket socket; DataInputStream in; OutputStream out;
 static final class Msg {int cmd,a,b;byte[] data;}
 static byte[] readFile(File f)throws IOException{try(InputStream i=new FileInputStream(f)){ByteArrayOutputStream b=new ByteArrayOutputStream();byte[] buf=new byte[4096];int n;while((n=i.read(buf))!=-1)b.write(buf,0,n);return b.toByteArray();}}
 static void save(File f,byte[] v)throws IOException{try(OutputStream o=new FileOutputStream(f)){o.write(v);}}
 static synchronized KeyPair key(Context c)throws Exception{
  File a=new File(c.getFilesDir(),"adb-private.pk8"),b=new File(c.getFilesDir(),"adb-public.x509");KeyFactory k=KeyFactory.getInstance("RSA");
  if(a.exists()&&b.exists())return new KeyPair(k.generatePublic(new X509EncodedKeySpec(readFile(b))),k.generatePrivate(new PKCS8EncodedKeySpec(readFile(a))));
  KeyPairGenerator gen=KeyPairGenerator.getInstance("RSA");gen.initialize(2048);KeyPair p=gen.generateKeyPair();save(a,p.getPrivate().getEncoded());save(b,p.getPublic().getEncoded());return p;
 }
 static void little(ByteBuffer b,BigInteger x,int n){for(int i=0;i<n;i++)b.put(x.shiftRight(8*i).byteValue());}
 static byte[] publicKey(KeyPair k)throws Exception{
  RSAPublicKey p=(RSAPublicKey)k.getPublic();BigInteger n=p.getModulus(),base=BigInteger.ONE.shiftLeft(32);
  ByteBuffer b=ByteBuffer.allocate(524).order(ByteOrder.LITTLE_ENDIAN);b.putInt(64);b.putInt(n.mod(base).modInverse(base).negate().intValue());little(b,n,256);little(b,BigInteger.ONE.shiftLeft(4096).mod(n),256);b.putInt(p.getPublicExponent().intValue());
  return (Base64.encodeToString(b.array(),Base64.NO_WRAP)+" nima@firetv\0").getBytes("UTF-8");
 }
 static byte[] sign(KeyPair k,byte[] token)throws Exception{
  if(token.length!=20)throw new IOException("Unexpected ADB auth token");
  byte[] prefix={0x30,0x21,0x30,0x09,0x06,0x05,0x2b,0x0e,0x03,0x02,0x1a,0x05,0x00,0x04,0x14};
  Cipher cipher=Cipher.getInstance("RSA/ECB/PKCS1Padding");cipher.init(Cipher.ENCRYPT_MODE,k.getPrivate());cipher.update(prefix);return cipher.doFinal(token);
 }
 void send(int cmd,int a,int b,byte[] v)throws IOException{
  int sum=0;for(byte x:v)sum+=x&255;ByteBuffer h=ByteBuffer.allocate(24).order(ByteOrder.LITTLE_ENDIAN);h.putInt(cmd).putInt(a).putInt(b).putInt(v.length).putInt(sum).putInt(cmd^(-1));out.write(h.array());out.write(v);out.flush();
 }
 Msg recv()throws IOException{
  byte[] h=new byte[24];in.readFully(h);ByteBuffer b=ByteBuffer.wrap(h).order(ByteOrder.LITTLE_ENDIAN);Msg m=new Msg();m.cmd=b.getInt();m.a=b.getInt();m.b=b.getInt();int n=b.getInt(),sum=b.getInt(),magic=b.getInt();if(magic!=(m.cmd^(-1))||n<0||n>1024*1024)throw new IOException("Invalid ADB packet");m.data=new byte[n];in.readFully(m.data);int check=0;for(byte x:m.data)check+=x&255;if(check!=sum)throw new IOException("ADB checksum");return m;
 }
 void connect(Context c)throws Exception{
  socket=new Socket();socket.connect(new InetSocketAddress("127.0.0.1",5555),3000);socket.setSoTimeout(45000);in=new DataInputStream(socket.getInputStream());out=socket.getOutputStream();
  send(CNXN,0x01000000,4096,"host::\0".getBytes("UTF-8"));KeyPair k=null;int auth=0;
  for(int j=0;j<6;j++){Msg m=recv();if(m.cmd==CNXN)return;if(m.cmd!=AUTH||m.a!=1)throw new IOException("ADB handshake rejected");if(k==null)k=key(c);if(auth==0)send(AUTH,2,0,sign(k,m.data));else if(auth==1)send(AUTH,3,0,publicKey(k));else throw new IOException("ADB authorization rejected");auth++;}
  throw new IOException("ADB connection failed");
 }
 String shell(String cmd)throws Exception{
  send(OPEN,1,0,("shell:"+cmd+"\0").getBytes("UTF-8"));ByteArrayOutputStream result=new ByteArrayOutputStream();int remote=0;boolean opened=false;
  while(true){Msg m=recv();if(m.cmd==OKAY&&m.b==1){remote=m.a;opened=true;}else if(m.cmd==WRTE&&m.b==1){if(result.size()+m.data.length>512*1024)throw new IOException("Output limit");result.write(m.data);send(OKAY,1,m.a,new byte[0]);}else if(m.cmd==CLSE&&m.b==1){if(opened)send(CLSE,1,m.a,new byte[0]);else throw new IOException("Shell refused");return result.toString("UTF-8");}}
 }
 static String run(Context c,String command)throws Exception{try(LocalAdb a=new LocalAdb()){a.connect(c);return a.shell(command);}}
 public void close()throws IOException{if(socket!=null)socket.close();}
}
EOF
cat > src/nima/tv/classic/TankMaintenance.java <<'EOF'
package nima.tv.classic;
import android.content.*;
import android.os.*;
import java.io.*;
final class TankMaintenance {
 static final String BUILD="288.6.8.8_user_688806320";
 static final String STOCK="com.amazon.tv.launcher/.ui.HomeActivity_vNext", STARTER="com.amazon.firehomestarter";
 static String check() {
  if(!"tank".equals(android.os.Build.DEVICE)||!BUILD.equals(android.os.Build.VERSION.INCREMENTAL))return "Unsupported device/build: "+android.os.Build.DEVICE+" / "+android.os.Build.VERSION.INCREMENTAL;
  try{String v=read(new File("/proc/version")).trim();if(!v.startsWith("Linux version 3.10.54+")||!v.contains("Apr 27")||!v.contains("2025"))return "Unsupported kernel: "+v;}
  catch(Exception e){return "Cannot verify kernel: "+e;}
  return "";
 }
 static String read(File f)throws IOException{try(InputStream in=new FileInputStream(f)){ByteArrayOutputStream o=new ByteArrayOutputStream();byte[] b=new byte[2048];int n;while((n=in.read(b))!=-1){o.write(b,0,n);if(o.size()>262144)throw new IOException("Output limit");}return o.toString("UTF-8");}}
 static File extract(Context c,String name,boolean executable)throws IOException{
  File f=new File(c.getFilesDir(),name);
  try(InputStream in=c.getAssets().open(name);FileOutputStream out=new FileOutputStream(f)){byte[] b=new byte[4096];int n;while((n=in.read(b))!=-1)out.write(b,0,n);out.getFD().sync();}
  if(executable&&!f.setExecutable(true,true))throw new IOException("Cannot set execute permission");
  return f;
 }
 static String quote(String s){return "'"+s.replace("'","'\"'\"'")+"'";}
 static String action(Context c,String op,String pkg)throws Exception{
  String guard=check();if(!guard.isEmpty())return guard;
  if(!op.equals("activate")&&!op.equals("restore")&&!op.equals("remove"))return "Unsupported action";
  if(op.equals("remove")&&(pkg==null||!pkg.matches("[a-zA-Z0-9_.]+")))return "Invalid package";
  if(SystemClock.elapsedRealtime()<60000)return "Device is still starting. Reopen this menu after startup.";
  String boot;
  try{boot=read(new File("/proc/sys/kernel/random/boot_id")).trim();}catch(Exception e){return "Cannot verify boot session. No changes made: "+e;}
  if(boot.length()<20)return "Cannot verify boot session. No changes made.";
  SharedPreferences p=c.getSharedPreferences("maintenance",0);
  if(boot.equals(p.getString("attempt_boot","")))return "Already attempted maintenance this boot. Reboot cleanly before attempting another operation.";
  File bin=extract(c,"tank-maintenance",true), dex=extract(c,"sethome.dex",false);
  String helper="CLASSPATH="+quote(dex.getAbsolutePath())+" app_process /system/bin nima.tv.classic.SetHome ";
  String restore="pm enable "+STOCK+"; pm enable "+STARTER+"; "+helper+"clear";
  String cmd;
  if(op.equals("activate"))cmd="if pm path nima.tv.classic | grep -q package:; then if pm disable "+STARTER+" && pm disable "+STOCK+" && "+helper+"claim; then echo NIMA_HOME_CONFIGURED; else "+restore+"; echo NIMA_HOME_FAILED_ROLLBACK_ATTEMPTED; fi; else echo NIMA_NOT_INSTALLED; fi";
  else if(op.equals("restore"))cmd=restore+"; echo NIMA_RESTORE_ATTEMPTED";
  else cmd="pm uninstall --user 0 "+pkg;
  cmd="if [ \"$(id -u)\" = 0 ]; then echo NIMA_ROOT_CONFIRMED; "+cmd+"; sync; echo NIMA_ACTION_DONE; else echo NIMA_ROOT_NOT_OBTAINED; fi";
  if(!p.edit().putString("attempt_boot",boot).commit())return "Cannot store safety marker. No changes made.";
  Process process=null;
  File log=new File(c.getFilesDir(),"maintenance.log");
  try{
   process=new ProcessBuilder(bin.getAbsolutePath(),"-c",cmd).redirectErrorStream(true).start();
   final Process pr=process;
   Thread reader=new Thread(()->{try(InputStream in=pr.getInputStream();FileOutputStream out=new FileOutputStream(log)){byte[] b=new byte[2048];int n,total=0;while((n=in.read(b))!=-1){if(total<262144)out.write(b,0,Math.min(n,262144-total));total+=n;}}catch(IOException ignored){}});
   reader.start();
   long end=SystemClock.elapsedRealtime()+65000;boolean exited=false;
   while(SystemClock.elapsedRealtime()<end){try{pr.exitValue();exited=true;break;}catch(IllegalThreadStateException e){Thread.sleep(250);}}
   if(!exited){pr.destroy();reader.join(2000);return "Maintenance timed out. Do not retry until a clean reboot. Check Home state first.\n"+(log.exists()?read(log):"");}
   reader.join(2000);
   String result=log.exists()?read(log):"";
   if(!result.contains("NIMA_ROOT_CONFIRMED"))return "No confirmed root; do not retry until a clean reboot.\n"+result;
   return result+"\nRoot session may leave SELinux permissive until reboot. Verify operation and reboot cleanly before another action.";
  }finally{if(process!=null)process.destroy();bin.delete();dex.delete();}
 }
}
EOF
cat > src/nima/tv/classic/Home.java <<'EOF'
package nima.tv.classic;
import android.app.*;
import android.content.*;
import android.content.pm.*;
import android.graphics.*;
import android.graphics.drawable.*;
import android.os.*;
import android.provider.Settings;
import android.view.*;
import android.widget.*;
import java.util.*;
public class Home extends Activity {
 LinearLayout root,row; SharedPreferences prefs; ArrayList<ResolveInfo> apps=new ArrayList<ResolveInfo>();
 int dp(float d){return Math.round(d*getResources().getDisplayMetrics().density);}
 @Override public void onCreate(Bundle b){super.onCreate(b);prefs=Frame.prefs(this);getWindow().getDecorView().setSystemUiVisibility(5894);showHome();}
 @Override public void onResume(){super.onResume();if(prefs!=null)Frame.apply(this,Frame.size(this,getPackageName()));}
 @Override public void onNewIntent(Intent i){super.onNewIntent(i);Frame.apply(this,Frame.size(this,getPackageName()));}
 @Override public void onBackPressed(){showHome();}
 void scan(){
  LinkedHashMap<String,ResolveInfo> map=new LinkedHashMap<String,ResolveInfo>();
  PackageManager pm=getPackageManager();
  for(String cat:new String[]{Intent.CATEGORY_LEANBACK_LAUNCHER,Intent.CATEGORY_LAUNCHER}){
   Intent q=new Intent(Intent.ACTION_MAIN);q.addCategory(cat);
   for(ResolveInfo a:pm.queryIntentActivities(q,0)){
    String p=a.activityInfo.packageName;
    if(!p.equals(getPackageName())&&!p.equals("com.amazon.tv.launcher")&&!hidden().contains(p)&&!map.containsKey(p))map.put(p,a);
   }
  }
  apps=new ArrayList<ResolveInfo>(map.values());Collections.sort(apps,new ResolveInfo.DisplayNameComparator(pm));
 }
 String pkg(ResolveInfo a){return a.activityInfo.packageName;}
 String label(ResolveInfo a){return String.valueOf(a.loadLabel(getPackageManager()));}
 void toast(String s){Toast.makeText(this,s,Toast.LENGTH_LONG).show();}
 TextView text(String s,int sp){TextView t=new TextView(this);t.setText(s);t.setTextColor(0xfff1f5f7);t.setTextSize(sp);return t;}
 GradientDrawable shape(int color,int stroke){GradientDrawable g=new GradientDrawable();g.setColor(color);g.setCornerRadius(dp(12));if(stroke!=0)g.setStroke(dp(2),stroke);return g;}
 StateListDrawable bg(){StateListDrawable d=new StateListDrawable();d.addState(new int[]{android.R.attr.state_focused},shape(0xff456579,0xffffffff));d.addState(new int[]{},shape(0xd9213541,0));return d;}
 Button button(String s){Button b=new Button(this);b.setText(s);b.setTextColor(-1);b.setTextSize(15);b.setAllCaps(false);b.setBackground(bg());b.setPadding(dp(12),dp(8),dp(12),dp(8));b.setFocusable(true);return b;}
 void add(LinearLayout l,View v,int w,int h){LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(w,h);p.setMargins(dp(5),dp(5),dp(5),dp(5));l.addView(v,p);}
 Set<String> favorites(){
  Set<String> saved=prefs.getStringSet("favorites",null);if(saved!=null)return new HashSet<String>(saved);
  LinkedHashSet<String> f=new LinkedHashSet<String>();
  for(ResolveInfo a:apps){String p=pkg(a).toLowerCase(Locale.US), n=label(a).toLowerCase(Locale.US);if(p.contains("youtube")||p.contains("chiaki")||n.contains("iptv")||n.contains("tivimate"))f.add(pkg(a));}
  for(ResolveInfo a:apps){if(f.size()>=3)break;f.add(pkg(a));}return f;
 }
 void showHome(){
  scan();root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);root.setPadding(dp(28),dp(16),dp(28),dp(20));root.setBackground(wallpaper());setContentView(root);
  LinearLayout header=new LinearLayout(this);header.setGravity(Gravity.CENTER_VERTICAL);TextView logo=text("N I M A   T V",17);header.addView(logo,new LinearLayout.LayoutParams(0,-2,1));
  LinearLayout clocks=new LinearLayout(this);clocks.setOrientation(1);clocks.setGravity(Gravity.RIGHT);
  TextClock clock=new TextClock(this);clock.setFormat12Hour("h:mm");clock.setFormat24Hour("HH:mm");clock.setTextSize(44);clock.setTextColor(-1);clocks.addView(clock);
  TextClock date=new TextClock(this);date.setFormat12Hour("EEE, MMM d");date.setFormat24Hour("EEE, MMM d");date.setTextColor(0xffdbe4e8);date.setTextSize(14);clocks.addView(date);header.addView(clocks);root.addView(header);
  root.addView(new View(this),new LinearLayout.LayoutParams(1,0,1));
  HorizontalScrollView scroll=new HorizontalScrollView(this);scroll.setHorizontalScrollBarEnabled(false);row=new LinearLayout(this);row.setGravity(Gravity.CENTER_VERTICAL);scroll.addView(row);root.addView(scroll,new LinearLayout.LayoutParams(-1,-2));
  Set<String> f=favorites();for(final ResolveInfo a:apps)if(f.contains(pkg(a)))tile(a,row);
  Button all=button("All apps");add(row,all,dp(100),dp(78));all.setOnClickListener(v->showApps());
  Button settings=button("Settings");add(row,settings,dp(100),dp(78));settings.setOnClickListener(v->settings());
  TextView foot=text("CLASSIC  •  ULTRA LITE",11);foot.setTextColor(0xffb9ccd5);root.addView(foot);
  if(row.getChildCount()>0)row.getChildAt(0).requestFocus();
 }
 void tile(final ResolveInfo a,LinearLayout parent){
  LinearLayout b=new LinearLayout(this);b.setOrientation(1);b.setGravity(Gravity.CENTER);b.setPadding(dp(6),dp(5),dp(6),dp(5));b.setBackground(bg());b.setFocusable(true);b.setClickable(true);
  ImageView icon=new ImageView(this);icon.setImageDrawable(a.loadIcon(getPackageManager()));b.addView(icon,new LinearLayout.LayoutParams(dp(34),dp(34)));
  TextView title=text(label(a),13);title.setGravity(Gravity.CENTER);title.setSingleLine(true);title.setEllipsize(android.text.TextUtils.TruncateAt.END);b.addView(title,new LinearLayout.LayoutParams(-1,-2));add(parent,b,dp(128),dp(78));
  b.setOnClickListener(v->launch(a));b.setOnLongClickListener(v->{appMenu(a);return true;});
 }
 void launch(ResolveInfo a){
  String p=pkg(a);if(!Frame.apply(this,Frame.size(this,p)) && Frame.size(this,p)!=100)toast("Frame permission unavailable. See Settings.");
  try{Intent i=new Intent(Intent.ACTION_MAIN);i.setComponent(new ComponentName(p,a.activityInfo.name));i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);startActivity(i);}catch(Exception e){toast("Cannot open "+label(a));Frame.apply(this,Frame.size(this,getPackageName()));}
 }
 void showApps(){
  scan();final String[] names=new String[apps.size()];for(int i=0;i<names.length;i++)names[i]=label(apps.get(i));
  new AlertDialog.Builder(this).setTitle("All apps").setItems(names,(d,w)->launch(apps.get(w))).setNegativeButton("Back",null).show();
 }
 void settings(){
  String[] opts={"Choose home apps","Display profiles","Global default size","Home screen size","Reset display to 100%","Enable Home button redirect","Accessibility / Home bridge","Fire TV settings","Appearance","Hidden apps","Manage installed apps","Default Home setup","Performance mode","About"};
  new AlertDialog.Builder(this).setTitle("Nima TV Settings").setItems(opts,(d,w)->{
   switch(w){
    case 0:choose();break;case 1:profiles();break;case 2:profile("global","Global default");break;case 3:profile(getPackageName(),"Home");break;
    case 4:Frame.lastP=-1;if(Frame.apply(this,100)){SharedPreferences.Editor ed=prefs.edit();for(String k:prefs.getAll().keySet())if(k.startsWith("scale:"))ed.remove(k);ed.putInt("scale:global",100).apply();toast("Reset complete");}else toast(Frame.error);break;
    case 5:boolean enable=!prefs.getBoolean("redirect",false);prefs.edit().putBoolean("redirect",enable).apply();toast("Home redirect "+(enable?"ON — enable accessibility bridge":"OFF"));break;
    case 6:openSettings(Settings.ACTION_ACCESSIBILITY_SETTINGS);break;case 7:openSettings(Settings.ACTION_SETTINGS);break;case 8:appearance();break;case 9:manageHidden();break;case 10:manageInstalled();break;case 11:homeSetup();break;case 12:performance();break;
    default:new AlertDialog.Builder(this).setTitle("Nima TV Classic 1.3").setMessage("Native launcher for Fire OS 5. Frame profiles use legacy overscan and require ADB WRITE_SECURE_SETTINGS. Some full-screen apps ignore overscan. Optional accessibility bridge uses window-state events only.").setPositiveButton("OK",null).show();
   }
  }).setNegativeButton("Back",null).show();
 }
 void openSettings(String action){try{startActivity(new Intent(action));}catch(Exception e){toast("Settings unavailable; use Fire TV settings or ADB.");}}
 void choose(){
  scan();Set<String> f=favorites();String[] names=new String[apps.size()];boolean[] checked=new boolean[apps.size()];
  for(int i=0;i<names.length;i++){names[i]=label(apps.get(i));checked[i]=f.contains(pkg(apps.get(i)));}
  new AlertDialog.Builder(this).setTitle("Home favorites").setMultiChoiceItems(names,checked,(d,w,c)->checked[w]=c).setPositiveButton("Save",(d,w)->{HashSet<String> n=new HashSet<String>();for(int i=0;i<checked.length;i++)if(checked[i])n.add(pkg(apps.get(i)));prefs.edit().putStringSet("favorites",n).apply();showHome();}).setNegativeButton("Cancel",null).show();
 }
 void profiles(){
  scan();String[] n=new String[apps.size()];for(int i=0;i<n.length;i++)n[i]=label(apps.get(i))+"   "+Frame.size(this,pkg(apps.get(i)))+"%";
  new AlertDialog.Builder(this).setTitle("Per-app display profiles").setItems(n,(d,w)->profile(pkg(apps.get(w)),label(apps.get(w)))).setNegativeButton("Back",null).show();
 }
 void profile(final String p,String title){
  LinearLayout l=new LinearLayout(this);l.setOrientation(1);l.setPadding(dp(20),dp(10),dp(20),dp(10));
  int current=Frame.size(this,p);TextView value=text(current+"%",24);l.addView(value);
  SeekBar s=new SeekBar(this);s.setMax(40);s.setProgress(current-60);s.setKeyProgressIncrement(1);s.setFocusable(true);l.addView(s);
  s.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener(){public void onProgressChanged(SeekBar b,int v,boolean u){value.setText((60+v)+"%");}public void onStartTrackingTouch(SeekBar b){}public void onStopTrackingTouch(SeekBar b){}});
  AlertDialog.Builder d=new AlertDialog.Builder(this).setTitle(title+" — frame size").setView(l).setPositiveButton("Save",(a,b)->{int pct=60+s.getProgress();prefs.edit().putInt("scale:"+p,pct).apply();if(p.equals("global")||p.equals(getPackageName())){Frame.lastP=-1;if(!Frame.apply(this,Frame.size(this,getPackageName())))toast("Saved; permission needed: "+Frame.error);else toast("Saved");}else toast("Saved — applied when app opens");}).setNegativeButton("Cancel",null);
  if(!p.equals("global"))d.setNeutralButton("Use global",(a,b)->{prefs.edit().remove("scale:"+p).apply();if(p.equals(getPackageName()))Frame.apply(this,Frame.size(this,p));});d.show();s.requestFocus();
 }
 Set<String> hidden(){return new HashSet<String>(prefs.getStringSet("hidden",Collections.<String>emptySet()));}
 void hide(String p){Set<String> h=hidden();h.add(p);prefs.edit().putStringSet("hidden",h).apply();showHome();}
 void manageHidden(){
  final ArrayList<String> h=new ArrayList<String>(hidden());Collections.sort(h);
  if(h.isEmpty()){toast("No hidden apps");return;}
  String[] names=new String[h.size()];for(int i=0;i<h.size();i++){try{names[i]=getPackageManager().getApplicationLabel(getPackageManager().getApplicationInfo(h.get(i),0)).toString();}catch(Exception e){names[i]=h.get(i);}}
  new AlertDialog.Builder(this).setTitle("Unhide app").setItems(names,(d,w)->{Set<String> n=hidden();n.remove(h.get(w));prefs.edit().putStringSet("hidden",n).apply();showHome();}).setNegativeButton("Back",null).show();
 }
 void copy(String title,String cmd){
  ((android.content.ClipboardManager)getSystemService(CLIPBOARD_SERVICE)).setPrimaryClip(ClipData.newPlainText(title,cmd));
  new AlertDialog.Builder(this).setTitle(title).setMessage(cmd+"\n\nCopied. Run in an authorized privileged shell if required. No changes have been made yet.").setPositiveButton("OK",null).show();
 }
 void info(String p){try{startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,android.net.Uri.parse("package:"+p)));}catch(Exception e){toast("App info unavailable");}}
 void uninstall(String p){try{startActivity(new Intent(Intent.ACTION_DELETE,android.net.Uri.parse("package:"+p)));}catch(Exception e){toast("Uninstall not available");}}
 void appMenu(ResolveInfo a){
  final String p=pkg(a);String[] actions={"Open","Frame size","Toggle favorite","Hide","App info / uninstall","Manage package"};
  new AlertDialog.Builder(this).setTitle(label(a)).setItems(actions,(d,w)->{switch(w){case 0:launch(a);break;case 1:profile(p,label(a));break;case 2:Set<String> f=favorites();if(!f.remove(p))f.add(p);prefs.edit().putStringSet("favorites",f).apply();showHome();break;case 3:hide(p);break;case 4:info(p);break;case 5:packageMenu(a.activityInfo.applicationInfo);break;}}).setNegativeButton("Back",null).show();
 }
 void manageInstalled(){
  final ArrayList<ApplicationInfo> list=new ArrayList<ApplicationInfo>(getPackageManager().getInstalledApplications(PackageManager.GET_DISABLED_COMPONENTS));
  Collections.sort(list,new ApplicationInfo.DisplayNameComparator(getPackageManager()));
  String[] labels=new String[list.size()];for(int i=0;i<list.size();i++){ApplicationInfo a=list.get(i);labels[i]=getPackageManager().getApplicationLabel(a)+" "+((a.flags&ApplicationInfo.FLAG_SYSTEM)!=0?"[System]":"")+(a.enabled?"":" [Disabled]");}
  new AlertDialog.Builder(this).setTitle("Installed apps").setItems(labels,(d,w)->packageMenu(list.get(w))).setNegativeButton("Back",null).show();
 }
 boolean protectedPackage(String p){
  if(!p.matches("[a-zA-Z0-9_.]+")||p.equals(getPackageName())||p.equals("android")||p.startsWith("com.android.")||p.startsWith("com.mediatek.")||p.startsWith("com.google.android."))return true;
  String[] guard={"tv.launcher","firehomestarter","avod","settings","bluetooth","wifi","venezia","identity","sync","devicecontrol","device.messaging","franktvinput","tv.ime","webview","platform","whisper","dialservice","turnstile","restapi","routing","discovery","katoch","cardinal","kinda","kindleautomatictimezone","tcomm","imp","aca","mas.client","prism","storm","ssdp","rdmapplication","logan","lightning","fdrw","tahoe"};
  for(String g:guard)if(p.contains(g))return true;return false;
 }
 boolean selectableSystem(ApplicationInfo a){
  if(protectedPackage(a.packageName))return false;
  String p=a.packageName;
  return p.equals("com.amazon.kids")||p.equals("com.amazon.tv.freetime")||p.contains("freetime")||p.contains("amazonkids")||getPackageManager().getLaunchIntentForPackage(p)!=null||getPackageManager().getLeanbackLaunchIntentForPackage(p)!=null;
 }
 void runAction(String title,String command,boolean offerShell){
  final ProgressDialog wait=ProgressDialog.show(this,title,"Connecting to local ADB. Accept the debugging prompt if shown.",true,false);
  new Thread(()->{String result;try{result=LocalAdb.run(this,command);}catch(Exception e){result="Local ADB unavailable: "+e.getMessage();}
   final String r=result;runOnUiThread(()->{if(isFinishing())return;wait.dismiss();AlertDialog.Builder dialog=new AlertDialog.Builder(this).setTitle(title).setMessage(r.trim().isEmpty()?"No output; verify in Settings.":r.trim()).setPositiveButton("OK",(d,w)->showHome());if(offerShell)dialog.setNeutralButton("Shell command",(d,w)->copy(title,command));dialog.show();});}).start();
 }
 void packageMenu(ApplicationInfo a){
  final String p=a.packageName;final boolean system=(a.flags&ApplicationInfo.FLAG_SYSTEM)!=0;
  String name=getPackageManager().getApplicationLabel(a).toString();
  ArrayList<String> ops=new ArrayList<String>();ops.add("App info");ops.add("Hide from Nima TV");
  if(!system&&!p.equals(getPackageName()))ops.add("Uninstall");
  if(system&&selectableSystem(a))ops.add("Uninstall for user 0 (real removal)");
  new AlertDialog.Builder(this).setTitle(name+(system&&protectedPackage(p)?" [Protected]":"")).setItems(ops.toArray(new String[0]),(d,w)->{String op=ops.get(w);if(op.equals("App info"))info(p);else if(op.equals("Hide from Nima TV"))hide(p);else if(op.equals("Uninstall"))uninstall(p);else new AlertDialog.Builder(this).setTitle("Uninstall "+name+"?").setMessage("Remove "+p+" for the primary device user, including its user data. The factory APK stays in /system. Uses one-shot maintenance and may require a reboot first; not a hide action. Recovery on Fire OS 5 is not guaranteed without reset. No other apps will be changed.").setPositiveButton("Uninstall",(x,y)->maintenance("Uninstall "+name,"remove",p)).setNegativeButton("Cancel",null).show();}).setNegativeButton("Back",null).show();
 }
 void performance(){
  new AlertDialog.Builder(this).setTitle("Performance mode").setMessage("Disable Android window and transition animations. No apps or services will be removed.").setPositiveButton("Enable",(d,w)->animationScales("0")).setNeutralButton("Restore 1x",(d,w)->animationScales("1")).setNegativeButton("Cancel",null).show();
 }
 void animationScales(String value){
  try{boolean ok=true;for(String k:new String[]{"window_animation_scale","transition_animation_scale","animator_duration_scale"})ok=Settings.Global.putString(getContentResolver(),k,value)&&ok;toast(ok?"Animation settings saved":"Permission needed");}catch(Exception e){toast("Grant WRITE_SECURE_SETTINGS via ADB first");}
 }
 static final String STOCK="com.amazon.tv.launcher/.ui.HomeActivity_vNext",STARTER="com.amazon.firehomestarter";
 String homeCommand(boolean restore){
  String guard="if [ \"$(getprop ro.product.device)\" != tank ] || ! getprop ro.build.fingerprint | grep -q 688806320; then echo UNSUPPORTED_BUILD; else ";
  if(restore)return guard+"pm enable "+STOCK+"; pm enable "+STARTER+"; fi";
  return guard+"if pm path nima.tv.classic | grep -q package:; then if pm disable "+STARTER+" && pm disable "+STOCK+"; then echo HOME_COMPONENTS_DISABLED; else pm enable "+STOCK+"; pm enable "+STARTER+"; echo FAILED_RESTORED; fi; else echo NIMA_NOT_INSTALLED; fi; fi";
 }
 void maintenance(String title,String op,String pkg){
  String guard=TankMaintenance.check();if(!guard.isEmpty()){toast(guard);return;}
  final ProgressDialog wait=ProgressDialog.show(this,title,"One-shot maintenance. The stick may restart. Do not unplug it.",true,false);
  new Thread(()->{String result;try{result=TankMaintenance.action(this,op,pkg);}catch(Exception e){result="Maintenance error: "+e+"\nDo not retry before a clean reboot.";}
   final String r=result;runOnUiThread(()->{if(isFinishing())return;wait.dismiss();new AlertDialog.Builder(this).setTitle(title).setMessage(r).setPositiveButton("OK",(d,w)->showHome()).show();});}).start();
 }
 void homeSetup(){
  String[] opts={"Check Tank compatibility","Try standard Home chooser","Activate permanent Home (Tank)","Restore Amazon Home","Optional Home redirect","Check current Home"};
  new AlertDialog.Builder(this).setTitle("Default Home").setItems(opts,(d,w)->{
   if(w==0){String g=TankMaintenance.check();toast(g.isEmpty()?"Exact Tank build detected. Root has not been attempted.":g);}
   else if(w==1){try{startActivity(new Intent(Settings.ACTION_HOME_SETTINGS));}catch(Exception e){toast("Fire OS blocks standard chooser");}}
   else if(w==2)new AlertDialog.Builder(this).setTitle("Permanent Home").setMessage("Exact Tank build only. One-shot root; a kernel failure can restart the stick. SELinux may remain permissive until reboot. Confirm phone ADB recovery works. Only the two stock Home components are changed.").setPositiveButton("Activate",(x,y)->{prefs.edit().putBoolean("redirect",false).apply();maintenance("Activate Home","activate",null);}).setNegativeButton("Cancel",null).show();
   else if(w==3)new AlertDialog.Builder(this).setTitle("Restore Amazon Home").setMessage("Re-enable stock Home with one-shot root. Reboot first if maintenance was already attempted this boot. Keep Nima installed until stock Home works.").setPositiveButton("Restore",(x,y)->{prefs.edit().putBoolean("redirect",false).apply();maintenance("Restore Home","restore",null);}).setNegativeButton("Cancel",null).show();
   else if(w==4){prefs.edit().putBoolean("redirect",true).apply();openSettings(Settings.ACTION_ACCESSIBILITY_SETTINGS);}
   else {Intent i=new Intent(Intent.ACTION_MAIN);i.addCategory(Intent.CATEGORY_HOME);ResolveInfo r=getPackageManager().resolveActivity(i,PackageManager.MATCH_DEFAULT_ONLY);toast(r==null?"No Home resolved":r.activityInfo.packageName+"/"+r.activityInfo.name);}
  }).setNegativeButton("Back",null).show();
 }
 final String[] themes={"Classic Mountain","Sea Dusk","Beach Cabin Lights","Lake Sunset","Minimal Dark","Custom photo"};
 void appearance(){
  String[] opts={"Theme","Background brightness","Import own photo"};
  new AlertDialog.Builder(this).setTitle("Appearance").setItems(opts,(d,w)->{
   if(w==0)new AlertDialog.Builder(this).setTitle("Choose theme").setSingleChoiceItems(themes,prefs.getInt("theme",0),(x,y)->{prefs.edit().putInt("theme",y).apply();x.dismiss();showHome();}).setNegativeButton("Cancel",null).show();
   else if(w==1){SeekBar b=new SeekBar(this);b.setMax(70);b.setProgress(prefs.getInt("dim",15));new AlertDialog.Builder(this).setTitle("Background dim").setView(b).setPositiveButton("Save",(x,y)->{prefs.edit().putInt("dim",b.getProgress()).apply();showHome();}).setNegativeButton("Cancel",null).show();}
   else {try{Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT);i.addCategory(Intent.CATEGORY_OPENABLE);i.setType("image/*");startActivityForResult(i,71);}catch(Exception e){toast("No file picker installed");}}
  }).setNegativeButton("Back",null).show();
 }
 @Override protected void onActivityResult(int r,int result,Intent data){super.onActivityResult(r,result,data);if(r!=71||result!=RESULT_OK||data==null||data.getData()==null)return;
  try{
   android.net.Uri u=data.getData();BitmapFactory.Options o=new BitmapFactory.Options();o.inJustDecodeBounds=true;
   try(java.io.InputStream in=getContentResolver().openInputStream(u)){BitmapFactory.decodeStream(in,null,o);}
   if(o.outWidth<=0||o.outHeight<=0)throw new java.io.IOException("Invalid image");
   int sample=1;while(Math.max(o.outWidth,o.outHeight)/sample>1600)sample*=2;o.inJustDecodeBounds=false;o.inSampleSize=sample;
   Bitmap b;try(java.io.InputStream in=getContentResolver().openInputStream(u)){b=BitmapFactory.decodeStream(in,null,o);}
   if(b==null)throw new java.io.IOException("Decode failed");
   try(java.io.FileOutputStream out=openFileOutput("wall.jpg",MODE_PRIVATE)){b.compress(Bitmap.CompressFormat.JPEG,85,out);}finally{b.recycle();}
   prefs.edit().putInt("theme",5).apply();showHome();
  }catch(Exception e){toast("Photo import failed: "+e.getMessage());}
 }
 Drawable wallpaper(){
  final int t=prefs.getInt("theme",0);Bitmap b=null;
  try{if(t==5)b=BitmapFactory.decodeFile(new java.io.File(getFilesDir(),"wall.jpg").getPath());else if(t>=1&&t<=3){try(java.io.InputStream in=getAssets().open("wall"+t+".jpg")){b=BitmapFactory.decodeStream(in);}}}catch(Exception ignored){}
  final Bitmap photo=b;final int dim=prefs.getInt("dim",15);
  if(t==0&&dim==0)return new Mountains();
  return new Drawable(){
   final Paint p=new Paint(Paint.FILTER_BITMAP_FLAG);final Mountains mountain=new Mountains();
   @Override public void draw(Canvas c){Rect r=getBounds();if(photo!=null){float scale=Math.max(r.width()/(float)photo.getWidth(),r.height()/(float)photo.getHeight());float w=photo.getWidth()*scale,h=photo.getHeight()*scale;c.save();c.clipRect(r);c.drawBitmap(photo,null,new RectF(r.centerX()-w/2,r.centerY()-h/2,r.centerX()+w/2,r.centerY()+h/2),p);c.restore();}
   else if(t==0||t==5){mountain.setBounds(r);mountain.draw(c);}
   else{int[][] colors={{0xff192d48,0xffb58483},{0xff162a3b,0xffbb8b5a},{0xff173b49,0xff77938d},{0xff111923,0xff243443}};int[] cc=colors[Math.min(3,t-1)];p.setShader(new LinearGradient(r.left,r.top,r.right,r.bottom,cc,null,Shader.TileMode.CLAMP));c.drawRect(r,p);p.setShader(null);if(t<=3){p.setColor(0xffeac696);c.drawCircle(r.left+r.width()*.76f,r.top+r.height()*.32f,r.height()*.075f,p);p.setColor(0xff193b49);c.drawRect(r.left,r.top+r.height()*.62f,r.right,r.bottom,p);if(t==2){float x=r.left+r.width()*.66f,y=r.top+r.height()*.52f;p.setColor(0xff332a25);c.drawRect(x,y,x+r.width()*.16f,y+r.height()*.18f,p);p.setColor(0xffffd68b);c.drawRect(x+r.width()*.04f,y+r.height()*.035f,x+r.width()*.075f,y+r.height()*.11f,p);}}}
   p.setColor((Math.round(dim*255/100f)<<24));c.drawRect(r,p);}
   @Override public void setAlpha(int a){}@Override public void setColorFilter(ColorFilter f){}@Override public int getOpacity(){return PixelFormat.OPAQUE;}
  };
 }
 final class Mountains extends Drawable {
  Paint p=new Paint(Paint.ANTI_ALIAS_FLAG);
  @Override public void draw(Canvas c){Rect b=getBounds();c.save();c.translate(b.left,b.top);c.scale(b.width()/1000f,b.height()/562f);
   p.setShader(new LinearGradient(0,0,0,562,new int[]{0xff19364e,0xff6e929b,0xffd9ae87},null,Shader.TileMode.CLAMP));c.drawRect(0,0,1000,562,p);p.setShader(null);p.setColor(0xffeed0a3);c.drawCircle(790,168,42,p);
   hill(c,0xff8da4aa,new float[]{0,340,180,170,265,265,403,72,555,246,650,148,1000,354});
   hill(c,0xffd5dfdf,new float[]{345,151,403,72,464,153,408,128,390,148,378,128});
   hill(c,0xff496c78,new float[]{0,360,173,254,326,348,545,228,760,330,895,241,1000,315});
   hill(c,0xff203d49,new float[]{0,426,190,338,340,428,574,326,785,413,1000,354});
   p.setShader(new LinearGradient(0,260,0,562,0x000b1820,0xf20b1820,Shader.TileMode.CLAMP));c.drawRect(0,260,1000,562,p);p.setShader(null);c.restore();
  }
  void hill(Canvas c,int color,float[] pts){Path path=new Path();path.moveTo(pts[0],pts[1]);for(int i=2;i<pts.length;i+=2)path.lineTo(pts[i],pts[i+1]);if(color!=0xffd5dfdf){path.lineTo(1000,562);path.lineTo(0,562);}path.close();p.setColor(color);c.drawPath(path,p);}
  @Override public void setAlpha(int a){} @Override public void setColorFilter(ColorFilter f){} @Override public int getOpacity(){return PixelFormat.OPAQUE;}
 }
}
EOF
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
BT="$SDK/build-tools/35.0.0"
PL="$SDK/platforms/android-35/android.jar"
# Download only at build time. Offline vector fallback is always available.
python3 - <<'PY'
import urllib.request, urllib.parse, hashlib, os, subprocess
photos=['Beach sunset (Unsplash).jpg','Beach hut on stilts (Unsplash).jpg','Sunset over lake.jpg']
for i,name in enumerate(photos,1):
 n=name.replace(' ','_')
 h=hashlib.md5(n.encode()).hexdigest()
 url='https://upload.wikimedia.org/wikipedia/commons/'+h[0]+'/'+h[:2]+'/'+urllib.parse.quote(n)
 try:
  req=urllib.request.Request(url,headers={'User-Agent':'NimaTVClassic/1.1 wallpaper build (public CC0 photos)'})
  with urllib.request.urlopen(req,timeout=12) as r: data=r.read(15*1024*1024+1)
  if len(data)>15*1024*1024: raise ValueError('Too large')
  tmp='out/photo%d.jpg'%i
  open(tmp,'wb').write(data)
  from PIL import Image
  with Image.open(tmp) as im:
   im.thumbnail((1280,720))
   im.convert('RGB').save('assets/wall%d.jpg'%i,quality=80,optimize=True)
  print('Embedded photo',i,name)
 except Exception as e: print('Photo fallback',i,str(e))
PY
"$BT/aapt" package -f -M AndroidManifest.xml -S res -A assets -I "$PL" -F out/base.apk
javac --release 8 -classpath "$PL" -d classes $(find src -name '*.java')
"$BT/d8" --min-api 22 --lib "$PL" --output dex $(find classes -name '*.class')
(cd dex && zip -q ../out/base.apk classes.dex)
"$BT/zipalign" -f 4 out/base.apk out/aligned.apk
if [ ! -f out/debug.keystore ]; then keytool -genkeypair -keystore out/debug.keystore -storepass android -keypass android -alias nima -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Nima TV Local Build" -noprompt; fi
"$BT/apksigner" sign --ks out/debug.keystore --ks-pass pass:android --key-pass pass:android --v1-signing-enabled true --v2-signing-enabled true --out out/NimaTV-Classic-1.3.apk out/aligned.apk
"$BT/apksigner" verify --min-sdk-version 22 --verbose out/NimaTV-Classic-1.3.apk
"$BT/aapt" dump badging out/NimaTV-Classic-1.3.apk
ls -lh out/NimaTV-Classic-1.3.apk
