import Foundation
#if os(iOS)
import StoreKit
#endif

final class DiamondStore {
    private weak var game:Game?
    // Device builds use StoreKit for the starter pack, including sandbox
    // testing. Disposable admin profiles and the desktop harness stay local.
    static func simulates(_ pack:DiamondPack,practice:Bool)->Bool {
        #if DEBUG && os(iOS)
        return practice || !pack.isStarter
        #elseif DEBUG
        return true
        #else
        return false
        #endif
    }
    func simulates(_ pack:DiamondPack)->Bool {
        guard let game else {return false}
        return Self.simulates(pack,practice:game.saves.isPractice(game.p.job))
    }
    private(set) var busy=false
    private(set) var awaitingApple=false
    #if os(iOS)
    private var products=[String:Product]()
    private var listener:Task<Void,Never>?
    deinit {listener?.cancel()}

    @MainActor private func deliver(_ result:VerificationResult<Transaction>) async ->Bool {
        guard case .verified(let transaction)=result,transaction.revocationDate==nil,
              transaction.productType == .consumable,let token=transaction.appAccountToken,
              let pack=DiamondPack.products.first(where:{$0.productID==transaction.productID}),
              !Self.simulates(pack,practice:false),
              let game,game.creditPack(transaction.productID,transaction:transaction.id,
                                       token:token,quantity:transaction.purchasedQuantity) else {return false}
        // Keep an unfinished StoreKit transaction available for redelivery
        // until the signed-in player's account revision has been committed.
        if game.saves.accountID != nil {
            guard let confirm=game.saves.confirmDelivery,await confirm() else {return false}
        }
        await transaction.finish()
        return true
    }
    #endif

    func attach(_ owner:Game) {
        game=owner
        #if os(iOS)
        listener=Task { @MainActor [weak self] in
            for await delivery in Transaction.updates {
                guard !Task.isCancelled,let self else {return}
                _=await self.deliver(delivery)
            }
        }
        Task { @MainActor [weak self] in
            for await delivery in Transaction.unfinished {
                guard let self else {return}
                _=await self.deliver(delivery)
            }
        }
        #endif
    }

    func refresh(for pack:DiamondPack) {
        #if os(iOS)
        guard !busy,!simulates(pack) else {return}
        let requested=DiamondPack.products.filter{!simulates($0)}.map(\.productID)
        products.removeAll()
        busy=true
        Task { @MainActor [weak self] in
            guard let self else {return}
            defer {self.busy=false}
            do {
                // A delayed approval may have arrived while the bag was full.
                for await result in Transaction.unfinished {
                    _=await self.deliver(result)
                }
                let found=try await Product.products(for:requested)
                self.products=Dictionary(uniqueKeysWithValues:found.filter{$0.type == .consumable}.map{($0.id,$0)})
                if self.products[pack.productID]==nil {self.note("gems.unavailable")}
            } catch {self.note("gems.unavailable")}
        }
        #endif
    }

    func price(_ pack:DiamondPack)->String? {
        #if DEBUG
        if simulates(pack) {return pack.usd}
        #endif
        #if os(iOS)
        return products[pack.productID]?.displayPrice
        #else
        return nil
        #endif
    }
    private func note(_ key:String) {
        if let game {game.shopNotice=game.tr(key)}
    }

    func purchase(_ pack:DiamondPack) {
        guard !busy,let game,game.b.screen == .shop,game.gemMenu.page == .packs else {return}
        let first=game.saves.firstPurchase(pack,job:game.p.job)
        if pack.isStarter {
            // Consume the displayed confirmation once, including on failure or cancellation.
            guard game.gemMenu.order == .starter,game.gemMenu.gearIndex==nil,
                  let review=game.gemMenu.starterReview else {return}
            game.gemMenu.starterReview=nil
            guard first,game.p.starterSpace,review.job==game.p.job,
                  price(pack)==review.price else {note("gems.failed");return}
        } else {
            guard game.gemMenu.order==nil,price(pack) != nil else {return}
        }
        #if DEBUG
        if simulates(pack) {
            var hero=game.p
            guard hero.simulatePack(pack,first:first),hero.valid else {note("gems.failed");return}
            game.saves.write(hero)
            guard game.saves.load(hero.job)?.walkBag==hero.walkBag else {note("gems.failed");return}
            game.b.p=hero
            game.shopNotice=""
            game.receivedDiamonds(pack.payout(first:first),job:hero.job,starter:pack.isStarter)
            return
        }
        #endif
        #if os(iOS)
        guard let product=products[pack.productID],AppStore.canMakePayments,
              !game.saves.isPractice(game.p.job) else {note("gems.unavailable");return}
        let job=game.p.job,token=game.saves.paymentToken(job)
        game.shopNotice=""
        busy=true;awaitingApple=true
        Task { @MainActor [weak self] in
            guard let self else {return}
            defer {self.busy=false;self.awaitingApple=false}
            do {
                // Persist the original recipient before asking Apple for payment.
                if game.saves.accountID != nil {
                    guard let confirm=game.saves.confirmDelivery,await confirm() else {self.note("gems.failed");return}
                }
                guard game.p.job==job,game.saves.firstPurchase(pack,job:job)==first,
                      game.b.screen == .shop,!game.showingReceipt,
                      !pack.isStarter || (game.gemMenu.order == .starter && game.p.starterSpace &&
                                          self.price(pack)==product.displayPrice) else {self.note("gems.failed");return}
                let result=try await product.purchase(options:[.appAccountToken(token)])
                self.awaitingApple=false
                switch result {
                case .success(let delivery):
                    if !(await self.deliver(delivery)) {self.note("gems.verify")}
                case .pending:self.note("gems.pending")
                case .userCancelled:break
                @unknown default:self.note("gems.failed")
                }
            } catch {self.note("gems.failed")}
        }
        #endif
    }
}
