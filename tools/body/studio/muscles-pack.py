import numpy as np,base64,cv2,struct
R='/home/user/DOGFOOD/native/'
# light: 72 ways round x 24 tilts (0 facing us, 1 edge on), three lamps, brightness kept as its square root over 2
AZ,TI=72,24; L=[]
for i in range(3):
    a=np.load(f'mus/b{i}.npy'); l=(a[...,:3]@np.array([.3,.59,.11],'f4')); A=a[...,3]; ys,xs=np.where(A>.5); cx,cy=(xs.min()+xs.max()+1)/2,(ys.min()+ys.max()+1)/2; r=(xs.max()-xs.min()+1)/2; l=np.where(A>.98,l/np.maximum(A,1e-3),0)
    t=(np.arange(TI)/(TI-1))*np.pi/2; az=np.arange(AZ)/AZ*2*np.pi; rr=np.minimum(np.sin(t),.985)[:,None]*r
    L.append(cv2.remap(l,(cx+rr*np.cos(az)-.5).astype('f4'),(cy-rr*np.sin(az)-.5).astype('f4'),cv2.INTER_LINEAR))
L=np.stack(L,-1); b=np.rint(np.sqrt(np.clip(L,0,4)/4)*255).astype('u1'); print(b.shape,b.reshape(-1,3).max(0)); s=base64.b64encode(b.tobytes()).decode()
open(R+'Engine/Sources/AppCore/Body/BodyLight.swift','w').write('''import Foundation

/* THE FRONT FIGURE'S LIGHT, for the body the engine draws itself: how bright that figure's skin is under each of its
   three lamps, by the way the skin faces. Measured from the same scene (tools/body/studio/muscles-light.py), not guessed. */
enum BodyLight {
    static let around = %d, tilts = %d
    /// Towards each lamp: behind on the left, behind on the right, behind overhead.
    static let lamps = [unit(P3(-3.5, 2.2, -4.5)), unit(P3(4, 1.7, -4)), unit(P3(0, 5.2, -3))]
    static let table: [P3] = {
        guard let d = Data(base64Encoded: packed), d.count == around * tilts * 3 else { return [P3](repeating: .zero, count: around * tilts) }
        func v(_ b: UInt8) -> Float { let s = Float(b) / 255 * 2; return s * s }
        let b = [UInt8](d)
        return (0..<around * tilts).map { P3(v(b[$0 * 3]), v(b[$0 * 3 + 1]), v(b[$0 * 3 + 2])) }
    }()

    /// What each lamp gives skin that faces `n`.
    static func on(_ n: P3) -> P3 {
        let t = acos(min(1, max(0, n.z))) / (.pi / 2) * Float(tilts - 1), a = (atan2(n.y, n.x) / (2 * .pi) + 1) * Float(around)
        let t0 = min(tilts - 2, Int(t)), ft = t - Float(t0), a0 = Int(a), fa = a - Float(a0)
        func at(_ i: Int, _ j: Int) -> P3 { table[i * around + j %% around] }
        return lerp(lerp(at(t0, a0), at(t0, a0 + 1), fa), lerp(at(t0 + 1, a0), at(t0 + 1, a0 + 1), fa), ft)
    }

    private static let packed = """
%s
"""
}
'''%(AZ,TI,'\n'.join(s[i:i+180] + '\\' for i in range(0,len(s),180)).rstrip('\\')))
for w,n in((0,'male'),(1,'female')):
    S=np.fromfile(f'mus/s{w}.pos','<f4').reshape(-1,3); X=np.fromfile(f'mus/x{w}.pos','<f4').reshape(-1,3); d=np.rint((X-S)/.05*32767).clip(-32767,32767).astype('<i2'); i=np.where(abs(d).max(1)>60)[0]
    b=b'UTS1'+struct.pack('<II',len(S),len(i))+i.astype('<u2').tobytes()+d[i].tobytes(); open(R+f'App/Resources/Body/body-form-{n}.bin','wb').write(b); print(n,len(b))
