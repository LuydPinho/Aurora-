import Foundation

/// Configurações gerais do AURORA. Edite aqui.
enum Config {
    /// Link usado no botão "Compartilhar AURORA".
    /// Quando o app estiver na App Store / TestFlight, troque por esse link.
    static let shareURL = "https://auroraproapk.blogspot.com/?m=0"
    static let shareText = "Conheça o AURORA, meu player de música!\nBaixe aqui: \(shareURL)"

    static let developerName = "Luyd Pinho"
    static let instagramHandle = "@luydpinhoofc"
    static let instagramURL = "https://www.instagram.com/luydpinhoofc?cnvx=cHhrZ2czb2w5bGJh"

    /// client_id gratuito do Jamendo (música livre e licenciada) — devportal.jamendo.com
    static let jamendoID = "af027d67"
}
