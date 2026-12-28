import Foundation
import Network

// A single reliable, ordered stream. Room discovery is local to Bonjour.
// No listener, browser or local-network permission request during solo play.
enum DuelPacket:Codable {
    case campJoin(String,DuelHero),campStart(String,DuelHero)
    case input(Int,DuelMove)
    case join(DuelHero),start(DuelHero),ready,move(DuelMove),state(DuelFrame),ping,leave
}
struct DuelStream {
    private var partial=Data()
    static let limit=32768
    enum Failure:Error {case oversized}
    static func encode(_ packet:DuelPacket)throws->Data {
        var data=try JSONEncoder().encode(packet)
        guard data.count<limit else {throw Failure.oversized}
        data.append(10)
        return data
    }
    mutating func read(_ data:Data)throws->[DuelPacket] {
        partial.append(data)
        var packets=[DuelPacket]()
        while let end=partial.firstIndex(of:10) {
            guard end-partial.startIndex<Self.limit,packets.count<64 else {throw Failure.oversized}
            packets.append(try JSONDecoder().decode(DuelPacket.self,from:partial[..<end]))
            partial.removeSubrange(...end)
        }
        guard partial.count<Self.limit else {throw Failure.oversized}
        return packets
    }
}

final class DuelLink {
    static let service="_sbs-duel4._tcp"
    static var parameters:NWParameters {
        let tcp=NWProtocolTCP.Options()
        tcp.noDelay=true
        let params=NWParameters(tls:nil,tcp:tcp)
        params.includePeerToPeer=true
        return params
    }
    static var campParameters:NWParameters {
        let params=parameters
        params.includePeerToPeer=false
        params.requiredInterfaceType = .wifi
        params.acceptLocalOnly=true
        return params
    }
    private var listener:NWListener?,browser:NWBrowser?,peer:NWConnection?
    // Only the serial reader touches its stream. A new connection gets a
    // fresh reader, so an old callback cannot feed bytes into a new room.
    private final class Reader {
        var stream=DuelStream()
        let queue=DispatchQueue(label:"astra.duel.read",qos:.userInitiated)
    }
    private var reader=Reader()
    private var endpoints=[String:NWEndpoint]()
    var rooms:[String] {endpoints.keys.sorted()}
    private(set) var code=""
    private(set) var running=false
    var connected:(()->Void)?
    var packet:((DuelPacket)->Void)?
    var failed:(()->Void)?
    func host(camp:String?=nil) {
        close()
        do {
            let l=try NWListener(using:camp==nil ? Self.parameters:Self.campParameters)
            listener=l
            code=String(Int.random(in:1000...9999))
            l.service=NWListener.Service(name:camp ?? ("Arena-"+code),type:Self.service)
            l.stateUpdateHandler={ [weak self,weak l] state in
                guard let self,let l,self.listener===l else {return}
                switch state {
                case .failed:self.fail()
                case .waiting:if camp==nil {self.fail()}
                case .ready:self.running=true
                default:break
                }
            }
            l.newConnectionHandler={ [weak self,weak l] client in
                guard let self,let l,self.listener===l,self.peer==nil else {client.cancel();return}
                self.connect(client)
            }
            l.start(queue:.main)
        } catch {fail()}
    }
    func search(camp:String?=nil) {
        close()
        let b=NWBrowser(for:.bonjour(type:Self.service,domain:nil),using:camp==nil ? Self.parameters:Self.campParameters)
        browser=b
        b.stateUpdateHandler={ [weak self,weak b] state in
            guard let self,let b,self.browser===b else {return}
            switch state {
            case .failed:self.fail()
            case .waiting:if camp==nil {self.fail()}
            case .ready:self.running=true
            default:break
            }
        }
        b.browseResultsChangedHandler={ [weak self,weak b] results,_ in
            guard let self,let b,self.browser===b else {return}
            self.endpoints.removeAll()
            for result in results {
                guard case let .service(name,_,_,_)=result.endpoint else {continue}
                if let camp {
                    guard name==camp,result.interfaces.contains(where:{$0.type == .wifi}) else {continue}
                    self.connect(NWConnection(to:result.endpoint,using:Self.campParameters))
                    return
                }
                guard name.hasPrefix("Arena-") else {continue}
                let number=String(name.dropFirst(6))
                guard number.count==4,number.allSatisfy({$0.isNumber}) else {continue}
                self.endpoints[number]=result.endpoint
            }
        }
        b.start(queue:.main)
    }
    func join(_ code:String) {
        guard let endpoint=endpoints[code],peer==nil else {fail();return}
        self.code=code
        connect(NWConnection(to:endpoint,using:Self.parameters))
    }
    func connect(_ connection:NWConnection) {
        peer=connection
        listener?.cancel();listener=nil;browser?.cancel();browser=nil
        connection.stateUpdateHandler={ [weak self,weak connection] state in
            guard let self,let connection,self.peer===connection else {return}
            switch state {
            case .ready:self.connected?();self.receive(connection)
            case .failed,.cancelled:self.fail()
            default:break
            }
        }
        connection.start(queue:.main)
    }
    private func receive(_ c:NWConnection) {
        c.receive(minimumIncompleteLength:1,maximumLength:16384) { [weak self,weak c] data,_,done,error in
            guard let self,let c,self.peer===c else {return}
            let reader=self.reader,ended=done || error != nil
            reader.queue.async { [weak self,weak c] in
                let packets=try? reader.stream.read(data ?? Data())
                DispatchQueue.main.async {
                    guard let self,let c,self.peer===c else {return}
                    guard let packets else {self.fail();return}
                    for value in packets {
                        guard self.peer===c else {return}
                        self.packet?(value)
                    }
                    guard self.peer===c else {return}
                    if ended {self.fail()} else {self.receive(c)}
                }
            }
        }
    }
    func send(_ packet:DuelPacket) {
        guard let c=peer else {return}
        do {
            c.send(content:try DuelStream.encode(packet),completion:.contentProcessed { [weak self,weak c] error in
                if let self,let c,self.peer===c,error != nil {self.fail()}
            })
        } catch {fail()}
    }
    private func fail() {close();failed?()}
    func close() {
        listener?.cancel();browser?.cancel();peer?.cancel()
        listener=nil;browser=nil;peer=nil;reader=Reader()
        running=false;endpoints.removeAll();code=""
    }
    deinit {close()}
}
