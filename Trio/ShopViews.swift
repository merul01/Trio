import SwiftUI

private struct StoreProduct: Identifiable {
    let id: String
    let name: String
    let detail: String
    let cents: Int

    static let collection = [
        StoreProduct(id: "deskmat", name: "Desk Mat", detail: "Charcoal felt", cents: 4800),
        StoreProduct(id: "tasklamp", name: "Task Lamp", detail: "Sage green", cents: 9600),
        StoreProduct(id: "notebook", name: "Everyday Notebook", detail: "Terracotta linen", cents: 1800),
        StoreProduct(id: "tray", name: "Catchall Tray", detail: "Light oak", cents: 3200)
    ]
}

private struct BagLine: Identifiable {
    let product: StoreProduct
    let quantity: Int
    var id: String { product.id }
    var cents: Int { product.cents * quantity }
}

private func price(_ cents: Int) -> String {
    (Decimal(cents) / 100).formatted(.currency(code: "USD"))
}

private struct DeliveryAddress {
    var name = ""
    var street = ""
    var apartment = ""
    var city = ""
    var region = ""
    var postalCode = ""
    var country = "United States"

    var isComplete: Bool {
        [name, street, city, region, postalCode].allSatisfy {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}

private struct ShopReceipt {
    let number: String
    let lines: [BagLine]
    var total: Int { lines.reduce(0) { $0 + $1.cents } }
}

struct ShopViews: View {
    let email: String
    let onSignOut: () -> Void
    let authorizeOrder: (TrialSample?, @escaping () -> Void) -> Void

    private enum Page { case collection, bag, checkout, receipt }
    @State private var page: Page = .collection
    @State private var quantities: [String: Int] = [:]
    @State private var address = DeliveryAddress()
    @State private var receipt: ShopReceipt?
    @State private var activeOrderAttempt: UUID?
    @AccessibilityFocusState private var receiptTitleFocused: Bool

    private var lines: [BagLine] {
        StoreProduct.collection.compactMap { product in
            guard let count = quantities[product.id], count > 0 else { return nil }
            return BagLine(product: product, quantity: count)
        }
    }
    private var count: Int { quantities.values.reduce(0, +) }
    private var total: Int { lines.reduce(0) { $0 + $1.cents } }

    var body: some View {
        VStack(spacing: 0) {
            navigationBar
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 1).id("top")
                        switch page {
                        case .collection: collection
                        case .bag: bag
                        case .checkout: checkout
                        case .receipt:
                            if let receipt { confirmation(receipt) }
                        }
                    }
                    .padding(.horizontal, 34)
                    .padding(.vertical, 28)
                    .frame(maxWidth: 1100)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: page) { _, newPage in
                    proxy.scrollTo("top", anchor: .top)
                    if newPage != .checkout { activeOrderAttempt = nil }
                    if newPage == .receipt { receiptTitleFocused = true }
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var navigationBar: some View {
        HStack(spacing: 20) {
            Button { page = .collection } label: {
                HStack(spacing: 9) {
                    Image(systemName: "square.stack.3d.up")
                        .foregroundStyle(.secondary)
                    Text("Form & Field")
                        .font(.system(size: 17, weight: .semibold))
                }
            }
            .buttonStyle(.plain)
            .help("Browse the collection")
            Spacer()
            Button { page = .bag } label: {
                Label("Bag (\(count))", systemImage: "bag")
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("shop.bag")
            Divider().frame(height: 18)
            Menu {
                Text(email)
                Divider()
                Button("Sign Out", action: onSignOut)
            } label: {
                Label("Account", systemImage: "person.crop.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityIdentifier("shop.account")
        }
        .padding(.horizontal, 30)
        .frame(height: 56)
        .background(.bar)
    }

    private var collection: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("The desk collection")
                .font(.system(size: 34, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 18)], spacing: 18) {
                ForEach(StoreProduct.collection) { product in
                    VStack(alignment: .leading, spacing: 0) {
                        Color(nsColor: .controlBackgroundColor)
                            .aspectRatio(1.5, contentMode: .fit)
                            .overlay {
                                Image(product.id)
                                    .resizable()
                                    .scaledToFill()
                                    .accessibilityHidden(true)
                            }
                            .clipped()
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(product.name).font(.headline)
                                Text(product.detail).font(.callout).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 5) {
                                Text(price(product.cents)).monospacedDigit()
                                Button("Add to Bag") {
                                    quantities[product.id, default: 0] += 1
                                }
                                .disabled(quantities[product.id, default: 0] >= 99)
                                .accessibilityLabel("Add \(product.name) to bag")
                                .accessibilityIdentifier("shop.add.\(product.id)")
                            }
                        }
                        .padding(16)
                    }
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(.quaternary)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
    }

    private var bag: some View {
        VStack(alignment: .leading, spacing: 24) {
            pageHeading("Shopping bag", back: "Collection", destination: .collection)
            if lines.isEmpty {
                ContentUnavailableView {
                    Label("Your bag is empty", systemImage: "bag")
                } actions: {
                    Button("Browse Collection") { page = .collection }
                }
                .frame(maxWidth: .infinity, minHeight: 260)
            } else {
                HStack(alignment: .top, spacing: 24) {
                    VStack(spacing: 0) {
                        ForEach(lines) { line in
                            if line.id != lines.first?.id { Divider() }
                            bagRow(line)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    summaryPanel {
                        Button("Checkout") { page = .checkout }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .accessibilityIdentifier("shop.checkout")
                    }
                }
            }
        }
    }

    private func bagRow(_ line: BagLine) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(line.product.id)
                .resizable()
                .scaledToFill()
                .frame(width: 78, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 7) {
                Text(line.product.name).font(.headline)
                Text(price(line.product.cents) + " each").foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Button { quantities[line.id] = line.quantity - 1 } label: {
                        Image(systemName: "minus")
                    }
                    .disabled(line.quantity <= 1)
                    .accessibilityLabel("Decrease \(line.product.name) quantity")
                    Text("\(line.quantity)").monospacedDigit()
                    Button { quantities[line.id] = line.quantity + 1 } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(line.quantity >= 99)
                    .accessibilityLabel("Increase \(line.product.name) quantity")
                }
                .controlSize(.small)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 10) {
                Text(price(line.cents)).monospacedDigit()
                Button("Remove") { quantities.removeValue(forKey: line.id) }
                    .buttonStyle(.link)
                    .accessibilityLabel("Remove \(line.product.name)")
            }
        }
        .padding(.vertical, 16)
    }

    private var checkout: some View {
        VStack(alignment: .leading, spacing: 24) {
            pageHeading("Checkout", back: "Shopping bag", destination: .bag)
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Delivery").font(.title2.weight(.semibold))
                    Text("Use a fictional address for this local order.")
                        .font(.callout).foregroundStyle(.secondary)
                    field("Full name", text: $address.name)
                    field("Street address", text: $address.street)
                    field("Apartment or suite (optional)", text: $address.apartment)
                    HStack(alignment: .top) {
                        field("City", text: $address.city)
                        field("State or region", text: $address.region)
                    }
                    HStack(alignment: .top) {
                        field("Postal code", text: $address.postalCode)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Country").font(.callout)
                            Picker("Country", selection: $address.country) {
                                ForEach(["United States", "Canada", "United Kingdom"], id: \.self) { Text($0) }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    Divider().padding(.vertical, 2)
                    Text("Payment").font(.title2.weight(.semibold))
                    Label("Test card •••• 4242", systemImage: "creditcard")
                    Text("This trial simulates payment and delivery.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                summaryPanel {
                    TrialClickButton(title: "Place Order", enabled: address.isComplete && !lines.isEmpty) { sample in
                        submitOrder(sample)
                    }
                    .frame(width: 230, height: 40)
                }
            }
        }
    }

    private func submitOrder(_ sample: TrialSample?) {
        guard page == .checkout, address.isComplete, !lines.isEmpty else { return }
        let attempt = UUID()
        let ordered = lines
        activeOrderAttempt = attempt
        authorizeOrder(sample) {
            guard activeOrderAttempt == attempt, page == .checkout else { return }
            activeOrderAttempt = nil
            receipt = ShopReceipt(number: "FF-" + attempt.uuidString.prefix(8), lines: ordered)
            quantities = [:]
            address = DeliveryAddress()
            page = .receipt
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.callout)
            TextField(title, text: text)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(title)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pageHeading(_ title: String, back: String, destination: Page) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { page = destination } label: {
                Label(back, systemImage: "chevron.left")
            }
            .buttonStyle(.link)
            Text(title)
                .font(.system(size: 34, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func summaryPanel<Content: View>(@ViewBuilder action: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Order summary").font(.title2.weight(.semibold))
            if page == .checkout {
                ForEach(lines) { line in
                    LabeledContent("\(line.quantity) × \(line.product.name)", value: price(line.cents))
                        .font(.callout)
                }
                Divider()
            }
            LabeledContent("Subtotal", value: price(total))
            LabeledContent("Delivery", value: "Free")
            Divider()
            LabeledContent("Total", value: price(total)).font(.headline)
            action()
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 3)
        }
        .frame(width: 230, alignment: .leading)
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
    }

    private func confirmation(_ receipt: ShopReceipt) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("Order confirmed")
                .font(.system(size: 34, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($receiptTitleFocused)
            Text("Order " + receipt.number).foregroundStyle(.secondary)
            Divider()
            ForEach(receipt.lines) { line in
                LabeledContent("\(line.quantity) × \(line.product.name)", value: price(line.cents))
            }
            Divider()
            LabeledContent("Total", value: price(receipt.total)).font(.headline)
            Text("Your local test order is complete. No payment was taken.")
                .foregroundStyle(.secondary)
            Button("Continue Shopping") { page = .collection }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(28)
        .frame(maxWidth: 470, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
        .frame(maxWidth: .infinity)
    }
}
