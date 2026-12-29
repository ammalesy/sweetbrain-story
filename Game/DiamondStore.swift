import Foundation
#if os(iOS) && !DEBUG
import StoreKit
#endif

final class DiamondStore {
    private weak var game:Game?
    private(set) var busy=false
    private(set) var awaitingApple=false
    #if os(iOS) && !DEBUG
    private var products=[String:Product]()
    private var listener:Task<Void,Never>?
    deinit {listener?.cancel()}

    @MainActor private func deliver(_ result:VerificationResult<Transaction>) async ->Bool {
        guard case .verified(let transaction)=result,transaction.revocationDate==nil,
              transaction.productType == .consumable,let token=transaction.appAccountToken,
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
        #if os(iOS) && !DEBUG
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

    func refresh() {
        #if os(iOS) && !DEBUG
        guard !busy else {return}
        busy=true
        Task { @MainActor [weak self] in
            guard let self else {return}
            defer {self.busy=false}
            do {
                let found=try await Product.products(for:DiamondPack.all.map(\.productID))
                self.products=Dictionary(uniqueKeysWithValues:found.filter{$0.type == .consumable}.map{($0.id,$0)})
                if self.products.isEmpty {self.note("gems.unavailable")}
            } catch {self.note("gems.unavailable")}
        }
        #endif
    }

    func price(_ pack:DiamondPack)->String? {
        #if DEBUG
        return pack.usd
        #elseif os(iOS)
        return products[pack.productID]?.displayPrice
        #else
        return nil
        #endif
    }
    private func note(_ key:String) {
        if let game {game.shopNotice=game.tr(key)}
    }

    func purchase(_ pack:DiamondPack) {
        guard !busy,let game,game.b.screen == .shop,game.gemMenu.page == .packs,
              price(pack) != nil else {return}
        #if DEBUG
        // A DEBUG build never starts a StoreKit request or payment.
        var hero=game.p
        guard hero.simulatePack(pack),hero.valid else {note("gems.failed");return}
        game.saves.write(hero)
        guard game.saves.load(hero.job)?.walkBag==hero.walkBag else {note("gems.failed");return}
        game.b.p=hero
        game.shopNotice=""
        game.receivedDiamonds(pack.amount,job:hero.job)
        #elseif os(iOS)
        guard let product=products[pack.productID],AppStore.canMakePayments,
              !game.saves.isPractice(game.p.job) else {note("gems.unavailable");return}
        let token=game.saves.paymentToken(game.p.job)
        busy=true;awaitingApple=true
        Task { @MainActor [weak self] in
            guard let self else {return}
            defer {self.busy=false;self.awaitingApple=false}
            do {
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
