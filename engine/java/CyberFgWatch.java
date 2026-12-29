import android.content.ComponentName;
import android.os.Binder;
import android.os.IBinder;
import android.os.Looper;
import android.os.Parcel;
import android.os.RemoteException;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Clean-room minimal foreground-package watcher for GT 30 PRO CYBER PRIME.
 * Runs via `CLASSPATH=/data/local/tmp/cyber_prime/fg_watch.dex app_process / CyberFgWatch`.
 * Uses runtime reflection on IActivityTaskManager$Stub / ITaskStackListener$Stub transaction IDs
 * so it avoids hardcoded Binder codes and compiles cleanly against standard android.jar.
 * Outputs `FG:<package>` on stdout whenever the focused app changes, then flushes immediately.
 */
public final class CyberFgWatch {
    private static final String ATM_IFACE = "android.app.IActivityTaskManager";
    private static final String TSL_IFACE = "android.app.ITaskStackListener";
    private static final int INTERFACE_TRANSACTION = 0x5f4e5446;

    private static int readIntField(Class<?> cls, String name, int fallback) {
        try {
            Field f = cls.getDeclaredField(name);
            f.setAccessible(true);
            return f.getInt(null);
        } catch (Throwable t) {
            return fallback;
        }
    }

    private static String queryTopPackage(Object atm, Method getFocusedTask) {
        try {
            Object taskInfo = getFocusedTask.invoke(atm);
            if (taskInfo == null) return "";
            Field topAct = taskInfo.getClass().getField("topActivity");
            ComponentName cn = (ComponentName) topAct.get(taskInfo);
            if (cn == null) return "";
            String pkg = cn.getPackageName();
            return pkg != null ? pkg : "";
        } catch (Throwable t) {
            return "";
        }
    }

    public static void main(String[] args) {
        try {
            Looper.prepareMainLooper();

            Class<?> atmCls = Class.forName("android.app.ActivityTaskManager");
            final Object atm = atmCls.getMethod("getService").invoke(null);
            if (atm == null) {
                System.err.println("ERR:ATM_NULL");
                System.exit(2);
            }

            final IBinder atmBinder = (IBinder) atm.getClass().getMethod("asBinder").invoke(atm);
            final Method getFocusedTask = atm.getClass().getMethod("getFocusedRootTaskInfo");

            Class<?> atmStub = Class.forName(ATM_IFACE + "$Stub");
            Class<?> tslStub = Class.forName(TSL_IFACE + "$Stub");

            final int txRegister = readIntField(atmStub, "TRANSACTION_registerTaskStackListener", -1);
            if (txRegister <= 0) {
                System.err.println("ERR:NO_TX_REGISTER");
                System.exit(3);
            }

            final int txStackChanged = readIntField(tslStub, "TRANSACTION_onTaskStackChanged", -1);
            final int txMovedFront = readIntField(tslStub, "TRANSACTION_onTaskMovedToFront", -1);
            final int txFocusChanged = readIntField(tslStub, "TRANSACTION_onTaskFocusChanged", -1);
            final int txDesc = readIntField(tslStub, "TRANSACTION_onTaskDescriptionChanged", -1);

            final AtomicBoolean dirty = new AtomicBoolean(true);
            final Object lock = new Object();

            Binder listener = new Binder() {
                @Override
                protected boolean onTransact(int code, Parcel data, Parcel reply, int flags) throws RemoteException {
                    if (code == INTERFACE_TRANSACTION) {
                        if (reply != null) reply.writeString(TSL_IFACE);
                        return true;
                    }
                    // Acknowledge all TaskStackListener callbacks safely without throwing
                    try {
                        data.enforceInterface(TSL_IFACE);
                    } catch (Throwable ignored) {
                        return super.onTransact(code, data, reply, flags);
                    }
                    if (code == txStackChanged || code == txMovedFront || code == txFocusChanged || code == txDesc) {
                        dirty.set(true);
                        synchronized (lock) {
                            lock.notifyAll();
                        }
                    }
                    if (reply != null && (flags & IBinder.FLAG_ONEWAY) == 0) {
                        reply.writeNoException();
                    }
                    return true;
                }
            };

            Parcel data = Parcel.obtain();
            Parcel reply = Parcel.obtain();
            try {
                data.writeInterfaceToken(ATM_IFACE);
                data.writeStrongBinder(listener);
                boolean ok = atmBinder.transact(txRegister, data, reply, 0);
                if (!ok) {
                    System.err.println("ERR:TRANSACT_FALSE");
                    System.exit(4);
                }
                reply.readException();
            } finally {
                data.recycle();
                reply.recycle();
            }

            System.out.println("READY");
            System.out.flush();

            String lastPkg = "";
            while (atmBinder.isBinderAlive()) {
                if (dirty.compareAndSet(true, false)) {
                    String pkg = queryTopPackage(atm, getFocusedTask);
                    if (!pkg.isEmpty() && !pkg.equals(lastPkg)) {
                        lastPkg = pkg;
                        System.out.println("FG:" + pkg);
                        System.out.flush();
                    }
                }
                synchronized (lock) {
                    try {
                        lock.wait(15000);
                    } catch (InterruptedException ie) {
                        break;
                    }
                }
            }
        } catch (Throwable t) {
            System.err.println("ERR:" + t.getClass().getSimpleName() + ":" + t.getMessage());
            System.exit(1);
        }
    }
}
