using System;
using System.Runtime.InteropServices;

// Experimental per-app audio policy. Windows 10 21H2 / Windows 11 interface.
// ABI reference: EarTrumpet IAudioPolicyConfigFactoryVariantFor21H2.cs (MIT).
public static class RcoAudioPolicy {
    [DllImport("combase.dll")] static extern int RoInitialize(uint type);
    [DllImport("combase.dll")] static extern void RoUninitialize();
    [DllImport("combase.dll")] static extern int RoGetActivationFactory(IntPtr name, ref Guid iid, out IntPtr factory);
    [DllImport("combase.dll", CharSet=CharSet.Unicode)] static extern int WindowsCreateString(string value, uint length, out IntPtr h);
    [DllImport("combase.dll")] static extern int WindowsDeleteString(IntPtr h);
    [DllImport("combase.dll")] static extern IntPtr WindowsGetStringRawBuffer(IntPtr h, out uint length);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int SetFn(IntPtr self, uint pid, int flow, int role, IntPtr endpoint);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int GetFn(IntPtr self, uint pid, int flow, int role, out IntPtr endpoint);
    static void Check(int hr) { if(hr<0) Marshal.ThrowExceptionForHR(hr); }
    static IntPtr H(string s) { if(String.IsNullOrEmpty(s)) return IntPtr.Zero; IntPtr h; Check(WindowsCreateString(s,(uint)s.Length,out h)); return h; }
    static string Read(IntPtr h) { if(h==IntPtr.Zero) return null; uint n; IntPtr p=WindowsGetStringRawBuffer(h,out n); return n==0?null:Marshal.PtrToStringUni(p,(int)n); }
    static IntPtr Slot(IntPtr f,int n) { return Marshal.ReadIntPtr(Marshal.ReadIntPtr(f),n*IntPtr.Size); }
    static T WithFactory<T>(Func<IntPtr,T> run) {
        int init=RoInitialize(0); if(init<0 && init!=unchecked((int)0x80010106)) Check(init);
        IntPtr name=IntPtr.Zero,f=IntPtr.Zero;
        try { name=H("Windows.Media.Internal.AudioPolicyConfig"); Guid iid=new Guid("ab3d4648-e242-459f-b02f-541c70306324"); Check(RoGetActivationFactory(name,ref iid,out f)); if(f==IntPtr.Zero) throw new InvalidOperationException("No audio policy factory"); return run(f); }
        finally { if(f!=IntPtr.Zero) Marshal.Release(f); if(name!=IntPtr.Zero) WindowsDeleteString(name); if(init>=0) RoUninitialize(); }
    }
    public static string Pack(string id) { if(String.IsNullOrEmpty(id)) return null; return @"\\?\SWD#MMDEVAPI#"+id+"#{e6327cad-dcec-4949-ae8a-991e976a79d2}"; }
    public static string Get(uint pid,int role) {
        return WithFactory<string>(delegate(IntPtr f) {
            GetFn fn=(GetFn)Marshal.GetDelegateForFunctionPointer(Slot(f,26),typeof(GetFn)); IntPtr h=IntPtr.Zero;
            try { int hr=fn(f,pid,0,role,out h); if(hr==unchecked((int)0x80070490) || hr==unchecked((int)0x80070002)) return null; Check(hr); return Read(h); }
            finally { if(h!=IntPtr.Zero) WindowsDeleteString(h); }
        });
    }
    public static void Set(uint pid,int role,string endpoint) {
        WithFactory<int>(delegate(IntPtr f) {
            SetFn fn=(SetFn)Marshal.GetDelegateForFunctionPointer(Slot(f,25),typeof(SetFn)); IntPtr h=H(endpoint);
            try { Check(fn(f,pid,0,role,h)); return 0; } finally { if(h!=IntPtr.Zero) WindowsDeleteString(h); }
        });
    }
}
