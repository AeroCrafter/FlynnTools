import Foundation

/// Every iPhone since the iPhone 8. Made by Tools/models.py from the hardware list in pymobiledevice3 11.69.1. Do not edit by hand.
/// Cycle ratings: apple.com/batteries/service-and-recycling
struct PhoneModel {
    let productType: String, name: String, board: String, platform: String
    let ratedCycles: Int
    static func find(_ p: String?) -> PhoneModel? { p.flatMap { p in all.first { $0.productType == p } } }
    static let all: [PhoneModel] = [
        .init(productType: "iPhone10,1", name: "iPhone 8", board: "D20AP", platform: "t8015", ratedCycles: 500),
        .init(productType: "iPhone10,2", name: "iPhone 8 Plus", board: "D21AP", platform: "t8015", ratedCycles: 500),
        .init(productType: "iPhone10,3", name: "iPhone X", board: "D22AP", platform: "t8015", ratedCycles: 500),
        .init(productType: "iPhone10,4", name: "iPhone 8", board: "D201AP", platform: "t8015", ratedCycles: 500),
        .init(productType: "iPhone10,5", name: "iPhone 8 Plus", board: "D211AP", platform: "t8015", ratedCycles: 500),
        .init(productType: "iPhone10,6", name: "iPhone X", board: "D221AP", platform: "t8015", ratedCycles: 500),
        .init(productType: "iPhone11,2", name: "iPhone XS", board: "D321AP", platform: "t8020", ratedCycles: 500),
        .init(productType: "iPhone11,4", name: "iPhone XS Max", board: "D331AP", platform: "t8020", ratedCycles: 500),
        .init(productType: "iPhone11,6", name: "iPhone XS Max", board: "D331PAP", platform: "t8020", ratedCycles: 500),
        .init(productType: "iPhone11,8", name: "iPhone XR", board: "N841AP", platform: "t8020", ratedCycles: 500),
        .init(productType: "iPhone12,1", name: "iPhone 11", board: "N104AP", platform: "t8030", ratedCycles: 500),
        .init(productType: "iPhone12,3", name: "iPhone 11 Pro", board: "D421AP", platform: "t8030", ratedCycles: 500),
        .init(productType: "iPhone12,5", name: "iPhone 11 Pro Max", board: "D431AP", platform: "t8030", ratedCycles: 500),
        .init(productType: "iPhone12,8", name: "iPhone SE (2nd gen)", board: "D79AP", platform: "t8030", ratedCycles: 500),
        .init(productType: "iPhone13,1", name: "iPhone 12 mini", board: "D52GAP", platform: "t8101", ratedCycles: 500),
        .init(productType: "iPhone13,2", name: "iPhone 12", board: "D53GAP", platform: "t8101", ratedCycles: 500),
        .init(productType: "iPhone13,3", name: "iPhone 12 Pro", board: "D53PAP", platform: "t8101", ratedCycles: 500),
        .init(productType: "iPhone13,4", name: "iPhone 12 Pro Max", board: "D54PAP", platform: "t8101", ratedCycles: 500),
        .init(productType: "iPhone14,2", name: "iPhone 13 Pro", board: "D63AP", platform: "t8110", ratedCycles: 500),
        .init(productType: "iPhone14,3", name: "iPhone 13 Pro Max", board: "D64AP", platform: "t8110", ratedCycles: 500),
        .init(productType: "iPhone14,4", name: "iPhone 13 mini", board: "D16AP", platform: "t8110", ratedCycles: 500),
        .init(productType: "iPhone14,5", name: "iPhone 13", board: "D17AP", platform: "t8110", ratedCycles: 500),
        .init(productType: "iPhone14,6", name: "iPhone SE (3rd gen)", board: "D49AP", platform: "t8110", ratedCycles: 500),
        .init(productType: "iPhone14,7", name: "iPhone 14", board: "D27AP", platform: "t8110", ratedCycles: 500),
        .init(productType: "iPhone14,8", name: "iPhone 14 Plus", board: "D28AP", platform: "t8110", ratedCycles: 500),
        .init(productType: "iPhone15,2", name: "iPhone 14 Pro", board: "D73AP", platform: "t8120", ratedCycles: 500),
        .init(productType: "iPhone15,3", name: "iPhone 14 Pro Max", board: "D74AP", platform: "t8120", ratedCycles: 500),
        .init(productType: "iPhone15,4", name: "iPhone 15", board: "D37AP", platform: "t8120", ratedCycles: 1000),
        .init(productType: "iPhone15,5", name: "iPhone 15 Plus", board: "D38AP", platform: "t8120", ratedCycles: 1000),
        .init(productType: "iPhone16,1", name: "iPhone 15 Pro", board: "D83AP", platform: "t8130", ratedCycles: 1000),
        .init(productType: "iPhone16,2", name: "iPhone 15 Pro Max", board: "D84AP", platform: "t8130", ratedCycles: 1000),
        .init(productType: "iPhone17,1", name: "iPhone 16 Pro", board: "D93AP", platform: "t8140", ratedCycles: 1000),
        .init(productType: "iPhone17,2", name: "iPhone 16 Pro Max", board: "D94AP", platform: "t8140", ratedCycles: 1000),
        .init(productType: "iPhone17,3", name: "iPhone 16", board: "D47AP", platform: "t8140", ratedCycles: 1000),
        .init(productType: "iPhone17,4", name: "iPhone 16 Plus", board: "D48AP", platform: "t8140", ratedCycles: 1000),
        .init(productType: "iPhone17,5", name: "iPhone 16e", board: "V59AP", platform: "t8140", ratedCycles: 1000),
        .init(productType: "iPhone18,1", name: "iPhone 17 Pro", board: "V53AP", platform: "t8150", ratedCycles: 1000),
        .init(productType: "iPhone18,2", name: "iPhone 17 Pro Max", board: "V54AP", platform: "t8150", ratedCycles: 1000),
        .init(productType: "iPhone18,3", name: "iPhone 17", board: "V57AP", platform: "t8150", ratedCycles: 1000),
        .init(productType: "iPhone18,4", name: "iPhone Air", board: "D23AP", platform: "t8150", ratedCycles: 1000),
        .init(productType: "iPhone18,5", name: "iPhone 17e", board: "V159AP", platform: "t8150", ratedCycles: 1000),
        .init(productType: "iPhone19,2", name: "iPhone 18 Pro", board: "V63AP", platform: "t8160", ratedCycles: 1000),
        .init(productType: "iPhone19,3", name: "iPhone 18 Pro Max", board: "V64AP", platform: "t8160", ratedCycles: 1000),
        .init(productType: "iPhone19,4", name: "iPhone Duo", board: "V68AP", platform: "t8160", ratedCycles: 1000),
        .init(productType: "iPhone19,7", name: "iPhone 18 Pro Max", board: "V64SAP", platform: "t8160", ratedCycles: 1000),
    ]
}
