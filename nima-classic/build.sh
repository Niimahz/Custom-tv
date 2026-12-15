#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p src/nima/tv/classic res/xml res/drawable out classes dex
cat > AndroidManifest.xml <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="nima.tv.classic" android:versionCode="1" android:versionName="1.0">
 <uses-sdk android:minSdkVersion="22" android:targetSdkVersion="22"/>
 <uses-permission android:name="android.permission.WRITE_SECURE_SETTINGS"/>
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
  if(p.equals(getPackageName()) || Frame.prefs(this).contains("scale:"+p)){
   Frame.apply(this,Frame.size(this,p));
  }
 }
 @Override public void onInterrupt(){}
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
    if(!p.equals(getPackageName())&&!p.equals("com.amazon.tv.launcher")&&!map.containsKey(p))map.put(p,a);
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
  scan();root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);root.setPadding(dp(28),dp(16),dp(28),dp(20));root.setBackground(new Mountains());setContentView(root);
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
  b.setOnClickListener(v->launch(a));b.setOnLongClickListener(v->{profile(pkg(a),label(a));return true;});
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
  String[] opts={"Choose home apps","Display profiles","Global default size","Home screen size","Reset display to 100%","Enable Home button redirect","Accessibility / Home bridge","Fire TV settings","About"};
  new AlertDialog.Builder(this).setTitle("Nima TV Settings").setItems(opts,(d,w)->{
   switch(w){
    case 0:choose();break;case 1:profiles();break;case 2:profile("global","Global default");break;case 3:profile(getPackageName(),"Home");break;
    case 4:Frame.lastP=-1;if(Frame.apply(this,100)){SharedPreferences.Editor ed=prefs.edit();for(String k:prefs.getAll().keySet())if(k.startsWith("scale:"))ed.remove(k);ed.putInt("scale:global",100).apply();toast("Reset complete");}else toast(Frame.error);break;
    case 5:boolean enable=!prefs.getBoolean("redirect",false);prefs.edit().putBoolean("redirect",enable).apply();toast("Home redirect "+(enable?"ON — enable accessibility bridge":"OFF"));break;
    case 6:openSettings(Settings.ACTION_ACCESSIBILITY_SETTINGS);break;case 7:openSettings(Settings.ACTION_SETTINGS);break;
    default:new AlertDialog.Builder(this).setTitle("Nima TV Classic 1.0").setMessage("Native launcher for Fire OS 5. Frame profiles use legacy overscan and require ADB WRITE_SECURE_SETTINGS. Some full-screen apps ignore overscan. Optional accessibility bridge uses window-state events only.").setPositiveButton("OK",null).show();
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
"$BT/aapt" package -f -M AndroidManifest.xml -S res -I "$PL" -F out/base.apk
javac -source 8 -target 8 -bootclasspath "$PL" -d classes $(find src -name '*.java')
"$BT/d8" --min-api 22 --lib "$PL" --output dex $(find classes -name '*.class')
(cd dex && zip -q ../out/base.apk classes.dex)
"$BT/zipalign" -f 4 out/base.apk out/aligned.apk
if [ ! -f out/debug.keystore ]; then keytool -genkeypair -keystore out/debug.keystore -storepass android -keypass android -alias nima -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Nima TV Local Build" -noprompt; fi
"$BT/apksigner" sign --ks out/debug.keystore --ks-pass pass:android --key-pass pass:android --v1-signing-enabled true --v2-signing-enabled true --out out/NimaTV-Classic-1.0.apk out/aligned.apk
"$BT/apksigner" verify --min-sdk-version 22 --verbose out/NimaTV-Classic-1.0.apk
"$BT/aapt" dump badging out/NimaTV-Classic-1.0.apk
ls -lh out/NimaTV-Classic-1.0.apk
