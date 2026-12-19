import Foundation
func runTests() {
    for initial: Float in [0,1] {
        let m = Control(kind:mute,channel:0,value:initial)
        let v = Control(kind:volume,channel:0,value:0.47)
        let s = plan([m],[v],2)!
        let muted = Control(kind:mute,channel:0,value:1)
        for _ in 0..<100 {
            precondition(changes(s,[m,v],true) == (initial == 1 ? [] : [muted]))
            precondition(changes(s,[muted,v],true) == [])
            precondition(changes(s,[muted,v],false) == (initial == 1 ? [] : [m]))
        }
        let data = try! JSONEncoder().encode(["A":s,"B":plan([],[v],2)!])
        let restored = try! JSONDecoder().decode(Journal.self,from:data)
        precondition(restored["A"]!.controls == [m,v])
        precondition(changes(restored["B"]!,[v],true)!.first!.value == 0)
        precondition(changes(s,[],false) == nil)
    }
    precondition(plan([],[],2) == nil)
    channelTests()
    print("PASS")
}

func channelTests() {
    let left = Control(kind:volume,channel:1,value:0.29)
    let right = Control(kind:volume,channel:2,value:0.75)
    precondition(plan([],[left],2) == nil)
    let s = plan([],[left,right],2)!
    let zero = changes(s,[left,right],true)!
    precondition(zero.count == 2 && zero.allSatisfy { $0.value == 0 })
    precondition(changes(s,zero,false) == [left,right])
    precondition(changes(s,[zero[0]],false) == nil)
}
