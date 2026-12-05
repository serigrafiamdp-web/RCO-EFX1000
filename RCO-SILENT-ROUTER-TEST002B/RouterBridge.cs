using System;
using System.IO;
using System.Text;
using System.Net;
using System.Net.Sockets;
using System.Threading;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Security.Cryptography;

// Control only. Never carries audio; no administrator or URL ACL needed.
public sealed class RcoBridgeRequest {
    public string Command, Session, Reply;
    public int Code=200;
    public readonly ManualResetEvent Done=new ManualResetEvent(false);
    public DateTime Deadline=DateTime.UtcNow.AddSeconds(90);
    public void Complete(int code,string json) { Code=code; Reply=json; Done.Set(); }
}
public sealed class RcoBridge : IDisposable {
    readonly TcpListener listener;
    public int Port {get;private set;}
    readonly ConcurrentQueue<RcoBridgeRequest> queue=new ConcurrentQueue<RcoBridgeRequest>();
    readonly Thread thread;
    readonly string webRoot;
    volatile bool running=true;
    int clients=0;
    public string Token {get;private set;}
    public RcoBridge(string root, bool local){
        webRoot=root;
        byte[] key=new byte[24]; using(var rng=RandomNumberGenerator.Create()) rng.GetBytes(key);
        Token=BitConverter.ToString(key).Replace("-","").ToLowerInvariant();
        TcpListener candidate=new TcpListener(IPAddress.Loopback,18462);
        try{candidate.Start(8);}catch(SocketException){candidate.Stop();if(!local)throw;candidate=new TcpListener(IPAddress.Loopback,0);candidate.Start(8);}
        listener=candidate;Port=((IPEndPoint)listener.LocalEndpoint).Port;
        thread=new Thread(Accept);thread.IsBackground=true;thread.Start();
    }
    public RcoBridgeRequest Next(){RcoBridgeRequest r; return queue.TryDequeue(out r)?r:null;}
    static bool OriginOK(string s){
        if(s=="https://serigrafiamdp-web.github.io")return true;
        Uri u;return Uri.TryCreate(s,UriKind.Absolute,out u)&&u.Scheme=="http"&&(u.Host=="localhost"||u.Host=="127.0.0.1")&&u.PathAndQuery=="/"&&String.IsNullOrEmpty(u.UserInfo);
    }
    void Accept(){while(running){try{var c=listener.AcceptTcpClient();if(Interlocked.Increment(ref clients)>8){Interlocked.Decrement(ref clients);c.Close();continue;}ThreadPool.QueueUserWorkItem(delegate{try{Serve(c);}catch{}finally{c.Close();Interlocked.Decrement(ref clients);}});}catch{if(!running)return;Thread.Sleep(100);}}}
    static void Write(NetworkStream s,int code,string origin,string json){
        byte[] b=Encoding.UTF8.GetBytes(json??"{}");string header="HTTP/1.1 "+code+(code==200?" OK":code==204?" No Content":" Error")+"\r\nConnection: close\r\nCache-Control: no-store\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: "+(code==204?0:b.Length)+"\r\n";
        if(OriginOK(origin))header+="Access-Control-Allow-Origin: "+origin+"\r\nVary: Origin\r\nAccess-Control-Allow-Methods: POST, OPTIONS\r\nAccess-Control-Allow-Headers: X-RCO-Token, X-RCO-Session\r\nAccess-Control-Allow-Private-Network: true\r\n";
        byte[] h=Encoding.ASCII.GetBytes(header+"\r\n");s.Write(h,0,h.Length);if(code!=204)s.Write(b,0,b.Length);
    }
    void Serve(TcpClient c){
        c.ReceiveTimeout=2500;c.SendTimeout=2500;using(var s=c.GetStream()){
            var raw=new List<byte>();while(raw.Count<8192){int x=s.ReadByte();if(x<0)return;raw.Add((byte)x);int n=raw.Count;if(n>=4&&raw[n-4]==13&&raw[n-3]==10&&raw[n-2]==13&&raw[n-1]==10)break;}
            if(raw.Count>=8192)return;
            string[] lines=Encoding.ASCII.GetString(raw.ToArray()).Split(new[]{"\r\n"},StringSplitOptions.None);string[] first=lines[0].Split(' ');if(first.Length!=3)return;
            var h=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);for(int i=1;i<lines.Length;i++){int k=lines[i].IndexOf(':');if(k>0){string name=lines[i].Substring(0,k);if(h.ContainsKey(name))return;h[name]=lines[i].Substring(k+1).Trim();}}
            string origin,host,token,session;h.TryGetValue("Origin",out origin);h.TryGetValue("Host",out host);h.TryGetValue("X-RCO-Token",out token);h.TryGetValue("X-RCO-Session",out session);
            if(host==("127.0.0.1:"+Port)&&first[0]=="GET"&&(first[1]=="/"||first[1]=="/index.html"||first[1]=="/RCO-SILENT-ROUTER-TEST002B.zip")){
                bool zip=first[1].EndsWith(".zip");string file=Path.Combine(webRoot,zip?"RCO-SILENT-ROUTER-TEST002B.zip":"index.html");
                if(!File.Exists(file)){Write(s,404,null,"{\"error\":\"Local web not found: extract router into the page folder\"}");return;}
                byte[] content=File.ReadAllBytes(file);if(content.Length>5000000){Write(s,413,null,"{}");return;}
                string hdr="HTTP/1.1 200 OK\r\nConnection: close\r\nCache-Control: no-store\r\nCross-Origin-Resource-Policy: same-origin\r\nContent-Type: "+(zip?"application/zip":"text/html; charset=utf-8")+"\r\nContent-Length: "+content.Length+"\r\n\r\n";
                byte[] bytes=Encoding.ASCII.GetBytes(hdr);s.Write(bytes,0,bytes.Length);s.Write(content,0,content.Length);return;
            }
            if(host!=("127.0.0.1:"+Port)||!OriginOK(origin)){Write(s,403,null,"{\"error\":\"Origin or host denied\"}");return;}
            string cmd=first[1];if(cmd!="/status"&&cmd!="/route"&&cmd!="/restore"&&cmd!="/heartbeat"&&cmd!="/app-open"&&cmd!="/app-ping"&&cmd!="/app-close"){Write(s,404,origin,"{}");return;}
            if(first[0]=="OPTIONS"){Write(s,204,origin,null);return;}
            if(first[0]!="POST"||token!=Token||String.IsNullOrEmpty(session)||session.Length!=32){Write(s,403,origin,"{\"error\":\"Invalid pairing code or session\"}");return;}
            foreach(char ch in session)if(!Uri.IsHexDigit(ch)){Write(s,403,origin,"{}");return;}
            string len;if(h.TryGetValue("Content-Length",out len)&&len!="0"||h.ContainsKey("Transfer-Encoding")){Write(s,400,origin,"{}");return;}
            var r=new RcoBridgeRequest{Command=cmd,Session=session};queue.Enqueue(r);
            if(!r.Done.WaitOne(90000)){Write(s,504,origin,"{\"error\":\"Router timeout\"}");return;}
            Write(s,r.Code,origin,r.Reply);
        }
    }
    public void Dispose(){running=false;listener.Stop();}
}
