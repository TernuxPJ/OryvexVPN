use std::collections::{BTreeMap, BTreeSet};
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Serialize};

use crate::error::Result;

const MOAT: &str = "https://bridges.torproject.org/moat/circumvention";
const ONIONOO: &str = "https://onionoo.torproject.org/details";
const CACHE_FILE: &str = "bridges.json";
const CACHE_MAX_AGE: Duration = Duration::from_secs(6 * 60 * 60);
const REQUEST_TIMEOUT: Duration = Duration::from_secs(25);

const PREFERENCE: &[&str] = &["obfs4", "webtunnel", "snowflake", "meek_lite", "meek"];
const PREFERENCE_TOWIX: &[&str] = &["webtunnel", "obfs4", "snowflake", "meek_lite", "meek"];
const KEEP_WEBTUNNEL_TOWIX: usize = 24;
const TOWIX_BATCH_SIZE: usize = 3;


/// Parses an optional Cloudflare Relay URL (`https://worker.workers.dev/?secret=...`)
/// configured via `--towix-relay` / `ORYVEXCORE_TOWIX_RELAY`.
pub fn towix_relay_parts() -> Option<(String, String)> {
    let raw = std::env::var("ORYVEXCORE_TOWIX_RELAY").ok()?;
    parse_towix_relay_url(&raw)
}

fn parse_towix_relay_url(raw: &str) -> Option<(String, String)> {
    let trimmed = raw.trim();
    let without_scheme = trimmed.strip_prefix("https://")?;
    let (authority_and_path, query) = without_scheme.split_once('?')?;
    let authority = authority_and_path.split('/').next()?.trim();
    if authority.is_empty() {
        return None;
    }
    let mut secret: Option<&str> = None;
    for pair in query.split('&') {
        if let Some(v) = pair.strip_prefix("secret=").or_else(|| pair.strip_prefix("key=")) {
            let v = v.trim();
            if !v.is_empty() {
                secret = Some(v);
                break;
            }
        }
    }
    Some((authority.to_string(), secret?.to_string()))
}

fn percent_encode_query_value(input: &str) -> String {
    let mut out = String::with_capacity(input.len() + 16);
    for &b in input.as_bytes() {
        if b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'~') {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{:02X}", b));
        }
    }
    out
}

/// Wraps an HTTPS Tor directory / BridgeDB URL so it routes through the user's
/// optional Towix Cloudflare Worker Relay (`https://<host>/?secret=<secret>&url=<target>`).
/// Note: WebTunnel bridge lines themselves are NOT rewritten because Tor WebTunnel
/// speaks raw unframed TCP after HTTP 101, which Cloudflare Workers HTTP fetch cannot proxy.
fn wrap_url_via_relay(target_url: &str, relay_host: &str, relay_secret: &str) -> String {
    format!(
        "https://{relay_host}/?secret={}&url={}",
        percent_encode_query_value(relay_secret),
        percent_encode_query_value(target_url)
    )
}

fn towix_relay_wrap_url(target_url: &str) -> String {
    if is_towix() {
        if let Some((relay_host, relay_secret)) = towix_relay_parts() {
            return wrap_url_via_relay(target_url, &relay_host, &relay_secret);
        }
    }
    target_url.to_string()
}

pub fn is_towix() -> bool {
    matches!(
        std::env::var("ORYVEXCORE_TOWIX")
            .unwrap_or_default()
            .trim()
            .to_ascii_lowercase()
            .as_str(),
        "1" | "true" | "yes" | "on"
    )
}

fn preference() -> &'static [&'static str] {
    if is_towix() {
        PREFERENCE_TOWIX
    } else {
        PREFERENCE
    }
}

pub const EMBEDDED_WEBTUNNEL: &[&str] = &[
    "webtunnel [2001:db8:e40f:2e7c:eaa0:a693:c904:6780]:443 63BC6E53914453BF8C4355082EC907E72E68B7C4 url=https://anoni.net/sgs/lol ver=0.0.3",
    "webtunnel [2001:db8:5985:711a:a60e:61a0:1260:b42e]:443 58DA67BD879E9239FCD4A590E25118BB2118CB3C url=https://fdmf.ch/QCjqMFJumKjWgB7BFaOc04dN ver=0.0.3",
    "webtunnel [2001:db8:4bf5:5825:626a:b253:3a97:7231]:443 4FA98FE9568D850B675CB828B9E84DE2E2B3B45C url=https://tor.kwe-private.net/E45hEt4K3GQCChZ4B7jfrQ2b ver=0.0.4",
    "webtunnel [2001:db8:365b:caab:1be4:d672:e78e:c09a]:443 5C4499F49EF591BB28F86DC63E48846F8E610764 url=https://mstdn.party/ou8MiapiZahngai6 ver=0.0.2",
    "webtunnel [2001:db8:8986:42b5:a784:ef30:f5cd:5e26]:443 07C77888D2367C25CA875E2174D9B225140940E9 url=https://nextcloud.privacy-vbox.de/iJmug5bRcsKeVv45h7a0fvkL ver=0.0.3",
    "webtunnel [2001:db8:a273:b501:5987:3660:5d1b:1603]:443 082B13E0A1E5D8D2585B6C84914B1810B7E884EC url=https://s3.vlue.dev/s33gf0iiidqo9lacdqzbjgy6 ver=0.0.3",
    "webtunnel [2001:db8:63b9:6800:b3f0:e360:b90c:2953]:443 0CCD302CACD212634B21499C6D4243B9363B6FD4 url=https://johns-tech-garden.com/bCnGKCIpQGga4LDzNH7fgZtD ver=0.0.3",
    "webtunnel [2001:db8:28ff:ae4f:c:9ef6:1722:ac46]:443 1098B4E153AB1666B4F63F48325A103FB005940F url=https://pod04.oneclickhost.eu/FeTyRXzPPAzwIjuxzWxwl09N ver=0.0.3",
    "webtunnel [2001:db8:e091:f9eb:f35c:5159:f61c:a762]:443 1508F567C54ECF5373CE2EF3BF02C62EEA1B320E url=https://tor.jmrp.io/7Zkw18j2NWGK9X7PiiPUQRJB ver=0.0.4",
    "webtunnel [2001:db8:beb:5884:ffcc:bfe3:2858:b06b]:443 1E242C749707B4A68A269F0D31311CE36CDFEC28 url=https://wt.gri.mw/74Fm0lKUWWMMjZpKf6iSC0UH ver=0.0.3",
    "webtunnel [2001:db8:a6c3:bdeb:9876:908f:cbf9:548b]:443 1F5056811B0E123CAD39AD0259F14F2880CA33F0 url=https://freesoftware.cloud/8675309 ver=0.0.1",
    "webtunnel [2001:db8:259c:faa6:24a9:cce0:c60f:4642]:443 23958FC105E58061AFD2DECC61D363F28AB36490 url=https://pod02.oneclickhost.eu/lzcHh4sbo8bOTwkc4IwkSxNS ver=0.0.3",
    "webtunnel [2001:db8:92ce:dea9:9efb:61f8:b7e2:4971]:443 291666C8F9E8736771E046DAC04FA4DA35F89467 url=https://deimos.fedfe1.xyz/13m07GMVvrE78vs1VZXl ver=0.0.3",
    "webtunnel [2001:db8:5e5b:6b4b:2bf3:6087:e7c5:b7f7]:443 3154681979E1CB737DB4A2D540C63F1B92B03995 url=https://tor1.woodie.dev/BXJGRHc8o82e4XheHZ2FCbeA ver=0.0.3",
    "webtunnel [2001:db8:6281:baa0:afc0:9579:b303:59a7]:443 377CF6FCBFD2E57D0775EA6F2E8D3EF0D8CDD02F url=https://cryptomeanscryptography.club/TfDS3X50Rf3dR5x3Q3vLS25o ver=0.0.3",
    "webtunnel [2001:db8:cc50:fa:264f:d1b8:79a:6a81]:443 38C7ADB125A7AEA7A668C5AE300F6DCEA6BFB340 url=https://surf.mysticboarding.cz/S2vNtMmDc72E3uSmAroQaUyj ver=0.0.1",
    "webtunnel [2001:db8:afc8:4fe0:c021:5377:36bf:e9b7]:443 3BDD7036FAC9CC81ADBA39E88637D5EF87350F1C url=https://speedtest.qs.ee/dI6HDfnDLSUiFV0MaLMEtcmv ver=0.0.3",
    "webtunnel [2001:db8:f438:b91d:7d4b:29c7:dfc5:d8f6]:443 3CF4E31CE59A45EC8B03DC844D068E77EE618EEA url=https://yandex.arkadag.org/hT9GykZMv0GOWiVKIbDfOOWf ver=0.0.3",
    "webtunnel [2001:db8:8e54:c386:c25e:3697:e8f8:377d]:443 3EE00C6568B9DC9F15D1479CEB954FC8856366C3 url=https://cyfog.net/nOzNIJFUBQWlGRhmACMeclRw ver=0.0.4",
    "webtunnel [2001:db8:80f:be74:6afc:2b7b:e1ca:1daf]:443 3FBF86ADCC8D39D30B3BE340FB0D87F64E64E7EE url=https://hongkong.dagestani.eu/thismustallbefakenews ver=0.0.3",
    "webtunnel [2001:db8:f3a2:b7f8:ce95:daa3:e49b:d094]:443 40C5CA8B09069310DBA8BFB87F2AE1ABF5C46ED6 url=https://sp-tr.bitcdn.ovh/whereisthisshortguy ver=0.0.3",
    "webtunnel [2001:db8:976:3d4a:a211:b114:a8e2:5b2d]:443 4F4571C3E0FD8D23C0C0AF76D63F7A5B08199A86 url=https://talnett.com/RLzWM1yDLRjlDiNxzdBQr8DR ver=0.0.3",
    "webtunnel [2001:db8:4e9:d2ce:4e26:5805:fcec:5735]:443 5312DD03A788658C475814450C9CB57CFFBCC8FF url=https://bdrmbdrmbdrm.com/JmdLDgzRjjnW17NPRNHTJrzn ver=0.0.3",
    "webtunnel [2001:db8:8e11:37cf:5167:5fce:4650:c2f8]:443 5AE50E81167318FE0A152D4F050C839DB42AB9B8 url=https://signaling.privacy-vbox.de/s6CjTuyWZOWe9Fbhl7ThQ5Lb ver=0.0.2",
    "webtunnel [2001:db8:bd88:ba8c:31d5:5bfc:e398:e22a]:443 5C416460CA3D1C72F89EAA654B668CE58943F1E0 url=https://www.readthefinemanual.net/LTi1BwOcMQmZ2kCGl1CK9plm ver=0.0.1",
    "webtunnel [2001:db8:5358:29a0:7290:1277:6e0a:717d]:443 708E39FB263E311F6F64A933D0B54750CD608131 url=https://2jl.cc ver=0.0.1",
    "webtunnel [2001:db8:c084:e101:c3b2:81c:a33d:ca0f]:443 2224645DF2C398FCB42F14D1042A4B93A44BCDE8 url=https://mail3.theyosh.nl/0L4veyRivhAewC4XBBgbM70f ver=0.0.4",
    "webtunnel [2001:db8:1d4c:baf8:3ecc:fdb9:9a07:c2f8]:443 2EBBBBCC1AFBA74ACC9297508ED2CCE2DAD0E92F url=https://n8n.ikebun.jp/129f3f0795e0b037b6e974864e691f0c ver=0.0.4",
    "webtunnel [2001:db8:272b:3cc6:66df:4d41:6895:cbcf]:443 316ACA10592957F567C6433846C5B0B4C35C858B url=https://docs.prevails.org/a0baef823aeeacee ver=0.0.3",
    "webtunnel [2001:db8:3845:2a14:bb9:481c:73c9:d237]:443 337F12771B8FBA072121C0978B8D5722B567609B url=https://www.cafe-kantholz.de/LceovFqcXy92Ji6Gx0rrUmmB ver=0.0.3",
    "webtunnel [2001:db8:ecdd:795b:81e3:f90a:4a52:b772]:443 4268FDA0435617984075BEEEDEA95226D3E29513 url=https://myprivatecloud82.fun/DM143fFEmqF1rgqtFtwqgFAFmt21uGPkmFq2ZT1f9pPlitj1 ver=0.0.3",
    "webtunnel [2001:db8:cc53:9d8f:41f4:ebdc:ef7d:adc1]:443 5AA94C138A5B9CCDB96EA0C7D6C587AF18230158 url=https://cdn.seo-manager.info/jXh2ONiCuMLsUyzJWq3HJaeE ver=0.0.3",
    "webtunnel [2001:db8:32b:33c3:d919:f00f:8da0:7ed8]:443 6308B7595D50C18A56DCB68F79C96E572595050C url=https://transformaforge.com/ee879925614ee1df9f81fab122c1bb748a7261bb2c44b8e2 ver=0.0.3",
    "webtunnel [2001:db8:77dc:4180:2d73:7fda:59f4:5284]:443 6F6C8E0069880AC253704507119464CE4BD1BA65 url=https://dev-test.catcat.pictures/Fj7VnJi1mjigUKBb2rJ1TeWJ ver=0.0.2",
    "webtunnel [2001:db8:ecb1:103a:4cd2:9747:f08d:757a]:443 7221AA7B6146D7762963D4DFB5F86618C48FE290 url=https://c.2jl.cc ver=0.0.3",
    "webtunnel [2001:db8:478b:ae89:51bf:9af7:3576:b7b7]:443 76A48CD150165E281E80676267919BB734151680 url=https://cool110.xyz/Cn4J4GAUglhVcUKeMEkQJt7L ver=0.0.1",
    "webtunnel [2001:db8:77cb:5ce6:9995:7466:7ffa:b3f8]:443 770EA6412C8D3997ABFFF7173A3E53F1D3660167 url=https://shallotfarm.org/jcHgyp7m90iQr9QaVSprq1wP ver=0.0.3",
    "webtunnel [2001:db8:aa16:aa07:b3:b4f0:a667:3f08]:443 775A648318DA1E1240EF0DEC038154B60696DE5B url=https://pod01.oneclickhost.eu/jLoIafiPpOBkJRJBN5mm6GPe ver=0.0.3",
    "webtunnel [2001:db8:7d9e:1aa:ee0d:4115:ac82:8007]:443 7CC64C882F0098BCE3AC6D1C14ED5BA017B15AD8 url=https://ie01-dub.beijing.st/sorryiamlateijustdontgiveafoook ver=0.0.3",
    "webtunnel [2001:db8:f37a:49d9:c85f:3e7b:eb39:853e]:443 7E8CB9592C97B8ADD03D374A8E207CAAE5121336 url=https://gia.shallotfarm.org/3IMx3r7r1hKVsW136nx9vVMD ver=0.0.1",
    "webtunnel [2001:db8:dd08:c58f:3aa5:756b:30e4:ffd7]:443 7EBE64BFD07F84D7C315F2264DEDD824A62DB749 url=https://metastable03.mori.yuka.org/VbP7vU6eaxTu2XE9dKCXErVn ver=0.0.3",
    "webtunnel [2001:db8:a6a7:b5e0:79ea:2feb:bd25:1692]:443 80BD5CE2FC5688C7B39DB8F115A3C90CA1D72364 url=https://nauka.edu.eu.org/O3t4PGJbeVJ68N5St5HMW7DE ver=0.0.4",
    "webtunnel [2001:db8:5556:4116:7011:c61d:f5bb:fc42]:443 8705A462A7F3AB0EB4548B4A2AD8EEEB1A202C2C url=https://capera.tel/H9AExWAVK0rWaHRuXZ8LZCb6 ver=0.0.1",
    "webtunnel [2001:db8:2ae3:679a:856c:c72a:2746:1a1b]:443 8943BF53C9561C75A7302ED59575EF71E2B26562 url=https://allium.heelsn.eu/X1uzc7J4omPPBbqkJMDgBtXP ver=0.0.3",
    "webtunnel [2001:db8:c525:22a6:6b6a:e916:9ef7:8152]:443 8A1EE5824071CA39E7D76BD579FB2AEF2B52E524 url=https://c.img-cdn.net/yE4s7KehTFyj/ ver=0.0.2",
    "webtunnel [2001:db8:3606:d9c5:1fa:bff3:1d62:7465]:443 900844EDD4FCFA9F7CE18C391A777F12FBFE1C1E url=https://wt5.wtqwert.top/asdfasdf1234wt5 ver=0.0.4",
    "webtunnel [2001:db8:4153:2734:a5fd:324a:77fe:7d3b]:443 91DE3D9DBAFB8A583CEE02448BBA8CADDE54735E url=https://5-ams.sports-streams.org/jdyLcFWUBl1jEjIkL2Bo2LCT ver=0.0.1",
    "webtunnel [2001:db8:fbfa:48b4:5520:53e6:24b4:eca0]:443 93807A85521915D7D2BA17725C08AC39035D1741 url=https://web.localenby.is/HmlgNcBbNgRJw862bJVxZRes ver=0.0.3",
    "webtunnel [2001:db8:1d30:ff54:bba:de27:3861:ff8c]:443 93F50F39F559F2BC2D0C8F936239017AC85AA9BE url=https://rabbithole2.net/4kHLbQkqWJV0Jxfk28H5MySc ver=0.0.1",
    "webtunnel [2001:db8:f3f8:1a33:dba0:17f6:35ce:24f3]:443 963668851C177DC162895A33F1473E32E1E4BE56 url=https://pod05.oneclickhost.eu/K5Fsvkz3SaWjVPm4i0vn5gIs ver=0.0.3",
    "webtunnel [2001:db8:157f:b0b0:4ee2:b754:ee1e:76d1]:443 96E16DE2F8DA38060D93A554DC56C90A681F6FE4 url=https://jochenkessler.de/D82XI88Vz3nttmFEc9OBXGRD ver=0.0.3",
    "webtunnel [2001:db8:6589:5555:e62f:68ab:8983:8e01]:443 98422E9D1648FFDB8F16C06CF58CD64B6C03A003 url=https://bridge-es.jmrp.io/hzry0yMJazasJuZZP09uCUtn ver=0.0.4",
    "webtunnel [2001:db8:8334:d3bf:4a0b:86b1:e2b6:a59c]:443 98455BF447EE853891921A5179B23C748F5DFCC7 url=https://e.img-cdn.net/BjUJxiqz5vi8E6WvDE/ ver=0.0.2",
    "webtunnel [2001:db8:345b:f823:7fe0:dec9:ee74:7525]:443 98A44ED60781F69A41B3CB4DCBA5ECE70D0AF247 url=https://b.img-cdn.net/3DV2SZvE8CrQ/ ver=0.0.2",
    "webtunnel [2001:db8:5a02:89f6:b9f9:212e:37ac:d49a]:443 9D4A06547A47EB46F59BC519800B0D82D0BD2D75 url=https://cdn.exonip.xyz/k7mQpR3xNvLwZsYu9bTcJfAe ver=0.0.3",
    "webtunnel [2001:db8:35c8:629c:c5f9:9167:6272:2e92]:443 9D542D1BCF5994FF21ED379AA68DD691F305E03C url=https://webtunnel.offblast.org/oaxifL26HqflyooEBmgvNgmt ver=0.0.3",
    "webtunnel [2001:db8:df91:d45f:47f9:2d09:3a9a:7c22]:443 A633EAF9A7DC0E715183359C38E4DAE4515D1EF7 url=https://nothing.localenby.is/srgV09L4fn4kdkoE0vP92nvK ver=0.0.3",
    "webtunnel [2001:db8:4b0:feea:81d8:72b9:95c1:cd62]:443 A6A5AF5E8410EB76647925F66AB2B5810A2C3791 url=https://wolkewolkewolke.zip/xrCyxOQH6HOe952fVtzKMGDN ver=0.0.2",
    "webtunnel [2001:db8:7ed3:a85b:fd0f:d2a8:ebbe:a588]:443 A82B7060501179D6131AF6BCCD5DF4EA5F0A0D59 url=https://kochenjessler.de/RhV075MQmlMKQXZ8Bei5AOeQ ver=0.0.3",
    "webtunnel [2001:db8:4953:96a1:8299:af7:7895:2800]:443 AFEA7AA741841104DD4B05BB40EB429D9D9984D3 url=https://cdn.yuvalbloch.com/hFu8FeeWjl9Fq4djXVFzuKPn ver=0.0.3",
    "webtunnel [2001:db8:ad13:e588:6629:afd2:cc58:6af5]:443 B51FD3150E208A600D00BCA5963B0EF5C867574F url=https://rot.ronaak.eu:443/iUFRXvAp3E3MHDiJ8453BaaM ver=0.0.2",
    "webtunnel [2001:db8:a379:1522:ea89:9c9d:59c8:1d5a]:443 B55A418B4F30181ED304EB2698EE58D283BEE5BF url=https://mirror.sanin.dev/f6VK8vgUKiq3HX6FHdbQpUaa ver=0.0.3",
    "webtunnel [2001:db8:77d3:3892:39fc:d459:869c:44e0]:443 B6650B31F73D0E82DFDD6302233AEA7DBA984DC1 url=https://dev.dumkatze.de/unpack-skinny-purr ver=0.0.3",
    "webtunnel [2001:db8:b91b:9b4c:8003:9671:eee:7f0a]:443 B80A80398FDE7F94C6C72F9429D8EA128663B780 url=https://ams1.cryptomeanscryptography.club/x50fjFEcivPj42GQKfOOnyw3 ver=0.0.3",
    "webtunnel [2001:db8:eb48:18d1:b5ac:62d0:da55:f164]:443 B9B09EDFAEA3824D6258DB017002899F368C9943 url=https://pablo.iki.fi/H5cdG6c0tO7sDwZgAfBixLZB ver=0.0.3",
    "webtunnel [2001:db8:8c88:1b17:d7ae:cb68:f28e:e31c]:443 C115DAC2FE991CA25DDD43D7D4D398FEA9AA4C01 url=https://foglab.net/t9crLwo4LzFDWHdwcGf9gFrk ver=0.0.4",
    "webtunnel [2001:db8:6d91:1d3e:230b:9d98:8e29:eefc]:443 C762244C9E351B4A63EF1EF4585A38535C3023D8 url=https://anastasia.anondns.net/atkzL9N85rspiiRudpeCh9gq ver=0.0.1",
    "webtunnel [2001:db8:4fe2:49d2:2b7d:8576:5ede:e177]:443 C9AB6F207432161589F1B994F44FFE28FBF211E2 url=https://www.jarlaxle.de/wzZhcKoNURYF5JUssKhC25Cg ver=0.0.3",
    "webtunnel [2001:db8:ae03:9e61:9e65:cce8:fdb6:66a8]:443 CD0DFB72DE3124704AEA1BEF3A2CCD62347F6376 url=https://www2.shallotfarm.org/gKOwKgm0McUdTydo3boBiFFM ver=0.0.3",
    "webtunnel [2001:db8:a62f:3205:a2b8:80f2:8491:9497]:443 CDCF334F257ACAD04A2C6CD9725B7FC686160912 url=https://meskio.net/eCDFZe3boSv+b2iqHiaY4ZgPxXBc ver=0.0.3",
    "webtunnel [2001:db8:da07:a178:646c:2d82:27a5:aa74]:443 CF0FB465964FD80892477909B3F771CDD3198F97 url=https://el-hacker.org/Tj95Vm4ZE4tSCsHcSx3Koyok ver=0.0.4",
    "webtunnel [2001:db8:747d:f959:7714:e5ea:b6d8:66e7]:443 CF1827C41B504EB3CCF3D4EDE7D8D88761F2039E url=https://sp-sk.bitcdn.ovh/standbakhdown ver=0.0.3",
    "webtunnel [2001:db8:2ce3:75bd:2da:f69f:d97a:7874]:443 CFB5DD5A5CC4AAB0435C1C5B27D46C0E2AB54C6E url=https://sexgrueselbox.ch/Tha8Iequ4Goo9ku ver=0.0.3",
    "webtunnel [2001:db8:289b:84cd:4be3:77f1:1cdd:9cb1]:443 D71C8E9C2180D2F35DEBF4A39BFCA6972F076D1C sni-imitation=yandex.ru,google.com,dzen.ru,vk.com,mail.ru,ozon.ru,ya.ru,www.wildberries.ru,rutube.ru,www.avito.ru,ok.ru,vkvideo.ru url=https://streaming.the-forgotten-tales.com/gz9X1VBgl0r1Xfx3dHdNl5Tl ver=0.0.3",
    "webtunnel [2001:db8:a0a3:3921:d668:34a7:5a6a:90f]:443 DAEFF07E181A420069F9944C12BAA0DE6FD59B6D url=https://nthpyro.dev ver=0.0.3",
    "webtunnel [2001:db8:90b3:8baf:14bd:bd83:2133:717]:443 DB9E6D6AB7A3C7C47682F31F6A7D5F819BA9276E url=https://cz.tradebotz.site/DmMthZQhWQLaiP6a6pygK3ho ver=0.0.4",
    "webtunnel [2001:db8:b705:a39c:b308:e898:e070:b8e8]:443 E1094D987D5116EE9D77124AD1500CF59B41628A url=https://le.nd-ai.de/b0153c441eef06cbdd84d071897459e1789b347758fe282a99b4088daf154a1a ver=0.0.3",
    "webtunnel [2001:db8:a8ef:febc:28c8:b865:8236:b47a]:443 E26D521C9C1A4C343EA7CCB34FE784F35AA31B47 url=https://wechatcommunities.top/4xsgSZnwOMBTIPeLGdXTcWZe ver=0.0.3",
    "webtunnel [2001:db8:a8b5:9d82:9ae6:354f:671:e5da]:443 E3AE862BBB49EA5FACF4FDF09C8F1FE0D6F3CE4B url=https://d.img-cdn.net/mExFXMqeh1PcoDRRyz/ ver=0.0.2",
    "webtunnel [2001:db8:90af:6d79:cafb:22d:9fc:8ba5]:443 E88DDF7ECA143274DDDC87D552C70110B8702367 url=https://topwager.bet/0a710ccee8e0ab2e2c6841833cb6a63a ver=0.0.4",
    "webtunnel [2001:db8:d3e0:e4e:ea8c:f13c:4b74:6c15]:443 ECE165E6510C15D4EA814D32B17D6A2E4A56938A url=https://cdn-46.triplebit.dev/beaXo6cho1eil2ai ver=0.0.2",
    "webtunnel [2001:db8:db12:d3f0:335f:5cb1:f305:bdd1]:443 F0657A8419A7C14027CD79D33CA018D9487CB302 url=https://heresthespace.com/oAH2lLnop5li9wV ver=0.0.3",
    "webtunnel [2001:db8:44:614b:42f5:f87c:7072:151]:443 F0C55D7B465C94F71A9A8F0479073BC02565DA36 url=https://quantentoast.de/CDgakmo0QO5Rvo2jRCtu4n9D ver=0.0.1",
    "webtunnel [2001:db8:f55d:9607:2c09:5e8c:32de:9a7f]:443 F1CF5DE3C36E879573C87295017AE25E60183EEA url=https://stream.lacka.day ver=0.0.3",
    "webtunnel [2001:db8:8a96:b122:e199:d511:c55e:6bcb]:443 F5038BA595B75BD87A295CA6060214CCD4280F2F url=https://bridges.lovethosetrains.com/iwCXEhbdY7ErwP8J4MRavyAj ver=0.0.3",
    "webtunnel [2001:db8:4fcd:461f:cbce:edea:fb74:a1e8]:443 F799A0A458365388600F54BD44A99B5887D54911 url=https://wt.aaronstory2026.xyz:2053/vicmackey ver=0.0.4",
    "webtunnel [2001:db8:2b84:8d:b5af:2b7c:2528:ecbc]:443 F99CFE52EDFF8EAA332CD73C1E638035210C0336 url=https://cdn-26.privacyguides.net/cFwsJGX85KZ4INwnDHvVxs0G ver=0.0.2",
    "webtunnel [2001:db8:2638:b1a0:f262:490b:f15c:6798]:443 FFBAE1B459A6CB5C6751F9BE72284EAB9E36CD0F url=https://steuern-sind-raub.ch/rohzaaSae8meith4oo ver=0.0.3",
];
const WORKED_FILE: &str = "bridges-worked.txt";
const WORKED_LINES_FILE: &str = "bridges-worked-lines.txt";
const FAST_REACH_TIMEOUT: Duration = Duration::from_millis(3000);

const EMBEDDED: &[&str] = &[
    "snowflake 192.0.2.3:80 2B280B23E1107BB62ABFC40DDCC8824814F80A72 fingerprint=2B280B23E1107BB62ABFC40DDCC8824814F80A72 url=https://1098762253.rsc.cdn77.org/ fronts=app.datapacket.com,www.datapacket.com ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,stun:stun.telnyx.com:3478,stun:stun.hot-chilli.net:3478,stun:stun.fitauto.ru:3478,stun:stun.m-online.net:3478 utls-imitate=hellorandomizedalpn",
    "snowflake 192.0.2.4:80 8838024498816A039FCBBAB14E6F40A0843051FA fingerprint=8838024498816A039FCBBAB14E6F40A0843051FA url=https://1098762253.rsc.cdn77.org/ fronts=app.datapacket.com,www.datapacket.com ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,stun:stun.telnyx.com:3478,stun:stun.hot-chilli.net:3478,stun:stun.fitauto.ru:3478,stun:stun.m-online.net:3478 utls-imitate=hellorandomizedalpn",
    "obfs4 146.57.248.225:22 10A6CD36A537FCE513A322361547444B393989F0 cert=K1gDtDAIcUfeLqbstggjIw2rtgIKqdIhUlHp82XRqNSq/mtAjp1BIC9vHKJ2FAEpGssTPw iat-mode=0",
    "obfs4 209.148.46.65:443 74FAD13168806246602538555B5521A0383A1875 cert=ssH+9rP8dG2NLDN2XuFw63hIO/9MNNinLmxQDpVa+7kTOa9/m+tGWT1SmSYpQ9uTBGa6Hw iat-mode=0",
    "obfs4 45.145.95.6:27015 C5B7CD6946FF10C5B3E89691A7D3F2C122D2117C cert=TD7PbUO0/0k6xYHMPW3vJxICfkMZNdkRrb63Zhl5j9dW3iRGiCx0A7mPhe5T2EDzQ35+Zw iat-mode=0",
    "obfs4 212.83.43.74:443 39562501228A4D5E27FCA4C0C81A01EE23AE3EE4 cert=PBwr+S8JTVZo6MPdHnkTwXJPILWADLqfMGoVvhZClMq/Urndyd42BwX9YFJHZnBB3H0XCw iat-mode=1",
    "obfs4 51.222.13.177:80 5EDAC3B810E12B01F6FD8050D2FD3E277B289A08 cert=2uplIpLQ0q9+0qMFrK5pkaYRDOe460LL9WHBvatgkuRr/SL31wBOEupaMMJ6koRE6Ld0ew iat-mode=0",
    "obfs4 37.218.245.14:38224 D9A82D2F9C2F65A18407B1D2B764F130847F8B5D cert=bjRaMrr1BRiAW8IE9U5z27fQaYgOhX1UCmOpg2pFpoMvo6ZgQMzLsaTzzQNTlm7hNcb+Sg iat-mode=0",
    "obfs4 212.83.43.95:443 BFE712113A72899AD685764B211FACD30FF52C31 cert=ayq0XzCwhpdysn5o0EyDUbmSOx3X/oTEbzDMvczHOdBJKlvIdHHLJGkZARtT4dcBFArPPg iat-mode=1",
];

const PT_BINARIES: &[(&str, &[&str])] = &[
    ("snowflake-client", &["snowflake"]),
    ("webtunnel-client", &["webtunnel"]),
    ("webtunnel", &["webtunnel"]),
    ("conjure-client", &["conjure"]),
    ("meek-client", &["meek", "meek_lite"]),
    (
        "lyrebird",
        &[
            "obfs4",
            "snowflake",
            "webtunnel",
            "meek_lite",
            "obfs3",
            "scramblesuit",
        ],
    ),
    (
        "liblyrebird.so",
        &[
            "obfs4",
            "snowflake",
            "webtunnel",
            "meek_lite",
            "obfs3",
            "scramblesuit",
        ],
    ),
    (
        "obfs4proxy",
        &["obfs4", "obfs3", "obfs2", "scramblesuit", "meek_lite"],
    ),
];

const ASKABLE: &[&str] = &[
    "obfs4",
    "snowflake",
    "webtunnel",
    "conjure",
    "meek_lite",
    "meek",
    "obfs3",
    "obfs2",
    "scramblesuit",
];

const PROBE_TIMEOUT: Duration = Duration::from_secs(8);
const REACH_TIMEOUT: Duration = Duration::from_millis(3000);
const KEEP_PER_TRANSPORT: usize = 6;
const UNTESTABLE: &[&str] = &["snowflake", "meek", "meek_lite", "conjure"];
const TOR_DESIGNATED_PORTS: &[u16] = &[9001, 9030, 9040, 9050, 9051, 9150];
const WEB_PORTS: &[u16] = &[80, 443];
const RELAYS_DEFAULT: usize = 40;

const SYSTEM_DIRS: &[&str] = &[
    "/usr/lib/tor/pluggable-transports",
    "/usr/lib64/tor/pluggable-transports",
    "/usr/libexec/tor/pluggable-transports",
    "/usr/local/lib/tor/pluggable-transports",
    "/usr/lib/tor-browser",
    "/opt/tor-browser/Browser/TorBrowser/Tor/PluggableTransports",
    "/usr/share/tor-browser/Browser/TorBrowser/Tor/PluggableTransports",
    "/Applications/Tor Browser.app/Contents/MacOS/Tor/PluggableTransports",
];

const HOME_DIRS: &[&str] = &[
    ".local/share/oryvexcore/pt",
    ".local/share/torbrowser/tbb/x86_64/tor-browser/Browser/TorBrowser/Tor/PluggableTransports",
    ".local/share/torbrowser/tbb/i686/tor-browser/Browser/TorBrowser/Tor/PluggableTransports",
    ".var/app/org.torproject.torbrowser-launcher/data/torbrowser/tbb/x86_64/tor-browser/Browser/TorBrowser/Tor/PluggableTransports",
    "tor-browser/Browser/TorBrowser/Tor/PluggableTransports",
    "Desktop/tor-browser/Browser/TorBrowser/Tor/PluggableTransports",
    "Downloads/tor-browser/Browser/TorBrowser/Tor/PluggableTransports",
    "Applications/Tor Browser.app/Contents/MacOS/Tor/PluggableTransports",
];

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Transport {
    pub protocols: Vec<String>,
    pub path: PathBuf,
}

#[derive(Debug, Clone, Default)]
pub struct Plan {
    pub lines: Vec<String>,
    pub transports: Vec<Transport>,
    pub missing: Vec<String>,
    pub source: &'static str,
}

impl Plan {
    pub fn is_empty(&self) -> bool {
        self.lines.is_empty()
    }
}

#[derive(Serialize, Deserialize)]
struct Cached {
    fetched: u64,
    country: String,
    lines: Vec<String>,
}

#[derive(Deserialize)]
struct OnionooReply {
    #[serde(default)]
    relays: Vec<OnionooRelay>,
}

#[derive(Deserialize)]
struct OnionooRelay {
    #[serde(default)]
    fingerprint: Option<String>,
    #[serde(default)]
    or_addresses: Option<Vec<String>>,
}

#[derive(Deserialize)]
struct MoatReply {
    #[serde(default)]
    settings: Vec<MoatSetting>,
    #[serde(default)]
    country: String,
}

#[derive(Deserialize)]
struct MoatSetting {
    bridges: MoatBridges,
}

#[derive(Deserialize)]
struct MoatBridges {
    #[serde(default, rename = "type")]
    kind: String,
    #[serde(default)]
    bridge_strings: Vec<String>,
}

pub fn transport_of(line: &str) -> Option<String> {
    let mut words = line.split_whitespace();
    let mut first = words.next()?;
    if first.eq_ignore_ascii_case("bridge") {
        first = words.next()?;
    }

    let head = first.chars().next()?;
    if head.is_ascii_digit() || head == '[' || first.contains('=') {
        return None;
    }

    Some(first.to_ascii_lowercase())
}

fn home() -> Option<PathBuf> {
    for name in ["HOME", "USERPROFILE"] {
        if let Some(value) = std::env::var(name).ok().filter(|v| !v.trim().is_empty()) {
            return Some(PathBuf::from(value));
        }
    }
    None
}

fn search_dirs() -> Vec<PathBuf> {
    let mut seen = BTreeSet::new();
    let mut dirs = Vec::new();
    let push = |dir: PathBuf, dirs: &mut Vec<PathBuf>, seen: &mut BTreeSet<PathBuf>| {
        if seen.insert(dir.clone()) {
            dirs.push(dir);
        }
    };

    if let Ok(extra) = std::env::var("ORYVEXCORE_TOR_PT_DIR") {
        for part in extra.split(';') {
            for entry in std::env::split_paths(part) {
                if !entry.as_os_str().is_empty() {
                    push(entry, &mut dirs, &mut seen);
                }
            }
        }
    }

    if let Ok(exe) = std::env::current_exe() {
        if let Some(beside) = exe.parent() {
            push(beside.join("pt"), &mut dirs, &mut seen);
            push(beside.to_path_buf(), &mut dirs, &mut seen);
        }
    }

    if let Ok(path) = std::env::var("PATH") {
        for entry in std::env::split_paths(&path) {
            if !entry.as_os_str().is_empty() {
                push(entry, &mut dirs, &mut seen);
            }
        }
    }

    for entry in SYSTEM_DIRS {
        push(PathBuf::from(entry), &mut dirs, &mut seen);
    }

    if let Some(base) = home() {
        for entry in HOME_DIRS {
            push(base.join(entry), &mut dirs, &mut seen);
        }
    }

    if let Some(local) = std::env::var("LOCALAPPDATA").ok().filter(|v| !v.is_empty()) {
        let base = PathBuf::from(local);
        push(
            base.join("Programs/Tor Browser/Browser/TorBrowser/Tor/PluggableTransports"),
            &mut dirs,
            &mut seen,
        );
    }

    dirs
}

fn runnable(path: &Path) -> bool {
    let Ok(meta) = std::fs::metadata(path) else {
        return false;
    };
    if !meta.is_file() {
        return false;
    }

    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        meta.permissions().mode() & 0o111 != 0
    }

    #[cfg(not(unix))]
    {
        true
    }
}

fn locate(name: &str) -> Option<PathBuf> {
    let filenames: Vec<String> = if cfg!(windows) {
        vec![format!("{name}.exe"), name.to_string()]
    } else {
        let under = name.replace('-', "_");
        let mut names = vec![name.to_string(), format!("lib{name}.so")];
        if under != name {
            names.push(format!("lib{under}.so"));
        }
        names
    };

    for dir in search_dirs() {
        for filename in &filenames {
            let candidate = dir.join(filename);
            if runnable(&candidate) {
                return Some(candidate);
            }
        }
    }

    None
}

fn methods_in(output: &str) -> Vec<String> {
    let mut found = Vec::new();

    for line in output.lines() {
        if let Some(rest) = line.trim().strip_prefix("CMETHOD ") {
            if let Some(name) = rest.split_whitespace().next() {
                let name = name.to_ascii_lowercase();
                if !found.contains(&name) {
                    found.push(name);
                }
            }
        }
    }

    found
}

fn ask(path: &Path) -> Option<Vec<String>> {
    use std::io::{BufRead, BufReader};
    use std::process::{Command, Stdio};

    let state = std::env::temp_dir().join("oryvexcore-pt-probe");
    std::fs::create_dir_all(&state).ok()?;

    let mut cmd = Command::new(path);
    cmd.env("TOR_PT_MANAGED_TRANSPORT_VER", "1")
        .env("TOR_PT_STATE_LOCATION", &state)
        .env("TOR_PT_EXIT_ON_STDIN_CLOSE", "1")
        .env("TOR_PT_CLIENT_TRANSPORTS", ASKABLE.join(","))
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null());
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        cmd.creation_flags(0x0800_0000);
    }
    let mut child = cmd.spawn().ok()?;

    let stdout = child.stdout.take()?;
    let (sender, receiver) = std::sync::mpsc::channel();
    std::thread::spawn(move || {
        let mut said = String::new();
        for line in BufReader::new(stdout).lines().map_while(|line| line.ok()) {
            let done = line.starts_with("CMETHODS DONE");
            said.push_str(&line);
            said.push('\n');
            if done {
                break;
            }
        }
        let _ = sender.send(said);
    });

    let said = receiver.recv_timeout(PROBE_TIMEOUT).ok();
    let _ = child.kill();
    let _ = child.wait();

    said.map(|said| methods_in(&said))
        .filter(|found| !found.is_empty())
}

pub fn discover_transports() -> Vec<Transport> {
    let mut claimed: BTreeSet<String> = BTreeSet::new();
    let mut found = Vec::new();

    for (binary, assumed) in PT_BINARIES {
        let Some(path) = locate(binary) else {
            continue;
        };

        let speaks = ask(&path).unwrap_or_else(|| {
            log::debug!("[*] {} did not answer, going by its name", path.display());
            assumed
                .iter()
                .map(|protocol| (*protocol).to_string())
                .collect()
        });

        let mine: Vec<String> = speaks
            .into_iter()
            .filter(|protocol| claimed.insert(protocol.clone()))
            .collect();

        if mine.is_empty() {
            continue;
        }

        found.push(Transport {
            protocols: mine,
            path,
        });
    }

    found
}

pub fn install_hint() -> &'static str {
    if cfg!(target_os = "windows") {
        "tor browser ships all of them and oryvexcore finds them there on its own; otherwise set \
         ORYVEXCORE_TOR_PT_DIR to the folder holding lyrebird.exe and snowflake-client.exe"
    } else if cfg!(target_os = "macos") {
        "install one with `brew install lyrebird`, or install tor browser, which ships all of \
         them where oryvexcore looks"
    } else {
        "install one with `dnf install obfs4` on fedora, `apt install lyrebird \
         snowflake-client` on debian or ubuntu, `pacman -S obfs4proxy` on arch; tor browser \
         ships all of them and oryvexcore finds them there on its own"
    }
}

fn http_client(through: Option<std::net::SocketAddr>) -> Result<reqwest::Client> {
    let mut builder = reqwest::Client::builder()
        .user_agent(crate::consts::UA_REGISTER)
        .timeout(REQUEST_TIMEOUT)
        // Certificates are checked unless ORYVEXCORE_INSECURE_TLS=1 says otherwise.
        .danger_accept_invalid_certs(crate::tls::insecure_http_clients());

    match through {
        Some(proxy) => {
            log::info!("[*] fetching bridges through the tunnel on {proxy}");
            builder = builder.proxy(reqwest::Proxy::all(format!("socks5h://{proxy}")).map_err(
                |e| crate::error::OryvexCoreError::Other(format!("bridge fetch through {proxy}: {e}")),
            )?);
        }
        None => {
            if let Some(upstream) = crate::upstream::configured() {
                builder = builder.proxy(upstream.as_reqwest_proxy()?);
            } else {
                builder = builder.no_proxy();
            }
        }
    }

    builder
        .build()
        .map_err(|e| crate::error::OryvexCoreError::Other(format!("bridge fetch: {e}")))
}

/// The country Moat should tailor its bridges to. Only ever what the user set by hand in
/// ORYVEXCORE_TOR_COUNTRY: oryvexcore never looks up where it is (no IP or country query).
fn detect_country() -> Option<String> {
    std::env::var("ORYVEXCORE_TOR_COUNTRY")
        .ok()
        .map(|code| code.trim().to_lowercase())
        .filter(|code| code.len() == 2 && code.chars().all(|c| c.is_ascii_alphabetic()))
}

fn ordered(mut grouped: BTreeMap<String, Vec<String>>) -> Vec<String> {
    let mut lines = Vec::new();

    for wanted in preference() {
        if let Some(found) = grouped.remove(*wanted) {
            lines.extend(found);
        }
    }
    for (_, found) in grouped {
        lines.extend(found);
    }

    lines
}

async fn from_settings(client: &reqwest::Client, country: Option<&str>) -> Option<Vec<String>> {
    let body = if is_towix() {
        match country {
            Some(code) => serde_json::json!({ "country": code, "transports": ["webtunnel"] }),
            None => serde_json::json!({ "transports": ["webtunnel"] }),
        }
    } else {
        match country {
            Some(code) => serde_json::json!({ "country": code }),
            None => serde_json::json!({}),
        }
    };

    let reply: MoatReply = client
        .post(towix_relay_wrap_url(&format!("{MOAT}/settings")))
        .header("Content-Type", "application/vnd.api+json")
        .json(&body)
        .send()
        .await
        .ok()?
        .json()
        .await
        .ok()?;

    let mut grouped: BTreeMap<String, Vec<String>> = BTreeMap::new();
    let mut order = Vec::new();
    for setting in reply.settings {
        if setting.bridges.bridge_strings.is_empty() {
            continue;
        }
        order.push(setting.bridges.kind.clone());
        grouped
            .entry(setting.bridges.kind)
            .or_default()
            .extend(setting.bridges.bridge_strings);
    }

    if grouped.is_empty() {
        return None;
    }

    log::info!(
        "[+] bridgedb answered for {} with {}",
        if reply.country.is_empty() {
            "this network"
        } else {
            &reply.country
        },
        order.join(", ")
    );

    let mut lines = Vec::new();
    for kind in order {
        if let Some(found) = grouped.remove(&kind) {
            lines.extend(found);
        }
    }

    Some(lines)
}

async fn from_builtin(client: &reqwest::Client) -> Option<Vec<String>> {
    let grouped: BTreeMap<String, Vec<String>> = client
        .get(towix_relay_wrap_url(&format!("{MOAT}/builtin")))
        .send()
        .await
        .ok()?
        .json()
        .await
        .ok()?;

    let lines = ordered(grouped);
    if lines.is_empty() {
        None
    } else {
        Some(lines)
    }
}

fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|since| since.as_secs())
        .unwrap_or(0)
}

fn read_cache(state: &Path) -> Option<Cached> {
    let raw = std::fs::read_to_string(state.join(CACHE_FILE)).ok()?;
    let cached: Cached = serde_json::from_str(&raw).ok()?;
    if cached.lines.is_empty() {
        None
    } else {
        Some(cached)
    }
}

fn write_cache(state: &Path, cached: &Cached) {
    let Ok(body) = serde_json::to_string_pretty(cached) else {
        return;
    };

    let path = state.join(CACHE_FILE);
    let temporary = state.join(format!("{CACHE_FILE}.new"));
    if std::fs::write(&temporary, body).is_err() {
        return;
    }

    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = std::fs::set_permissions(&temporary, std::fs::Permissions::from_mode(0o600));
    }

    let _ = std::fs::rename(&temporary, &path);
}

fn dedup(lines: Vec<String>) -> Vec<String> {
    let mut seen = BTreeSet::new();
    lines
        .into_iter()
        .map(|line| line.trim().to_string())
        .filter(|line| !line.is_empty())
        .filter(|line| seen.insert(line.clone()))
        .collect()
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Relays {
    Off,
    Also(usize),
    Only(usize),
}

pub fn relay_policy() -> Relays {
    let raw = std::env::var("ORYVEXCORE_TOR_RELAYS").unwrap_or_default();
    let spec = raw.trim().to_ascii_lowercase();

    match spec.as_str() {
        "off" | "no" | "0" | "false" | "none" => Relays::Off,
        "" | "auto" | "on" | "yes" | "true" => Relays::Also(RELAYS_DEFAULT),
        "only" | "relays" => Relays::Only(RELAYS_DEFAULT),
        _ => match spec.strip_prefix("only:").unwrap_or(&spec).parse::<usize>() {
            Ok(count) if count > 0 => {
                let count = count.min(400);
                if spec.starts_with("only") {
                    Relays::Only(count)
                } else {
                    Relays::Also(count)
                }
            }
            _ => Relays::Also(RELAYS_DEFAULT),
        },
    }
}

fn relay_ports_are_open() -> bool {
    std::env::var("ORYVEXCORE_TOR_RELAY_PORTS")
        .map(|value| matches!(value.trim().to_ascii_lowercase().as_str(), "any" | "all"))
        .unwrap_or(false)
}

pub fn relay_line(fingerprint: &str, address: &str, web_only: bool) -> Option<String> {
    let parsed: std::net::SocketAddr = address.parse().ok()?;
    let port = parsed.port();

    if TOR_DESIGNATED_PORTS.contains(&port) {
        return None;
    }
    if web_only && !WEB_PORTS.contains(&port) {
        return None;
    }

    let id = fingerprint.trim().to_ascii_uppercase();
    if id.len() != 40 || !id.chars().all(|c| c.is_ascii_hexdigit()) {
        return None;
    }

    Some(format!("{address} {id}"))
}

async fn from_relays(client: &reqwest::Client, want: usize) -> Option<Vec<String>> {
    let web_only = !relay_ports_are_open();

    log::info!(
        "[*] asking onionoo for running relays to use as plain bridges{}",
        if web_only { " on ports 80 and 443" } else { "" }
    );

    let onionoo_url = towix_relay_wrap_url(&format!(
        "{ONIONOO}?type=relay&running=true&fields=fingerprint,or_addresses"
    ));
    let answer = match client
        .get(onionoo_url)
        .send()
        .await
    {
        Ok(answer) => answer,
        Err(e) => {
            log::warn!("[-] onionoo did not answer: {e}");
            return None;
        }
    };

    let reply = match answer.json::<OnionooReply>().await {
        Ok(reply) => reply,
        Err(e) => {
            log::warn!("[-] onionoo sent something unreadable: {e}");
            return None;
        }
    };

    let mut lines: Vec<String> = Vec::new();
    for relay in &reply.relays {
        let fingerprint = match &relay.fingerprint {
            Some(id) => id,
            None => continue,
        };
        for address in relay.or_addresses.iter().flatten() {
            if let Some(line) = relay_line(fingerprint, address, web_only) {
                lines.push(line);
            }
        }
    }

    if lines.is_empty() {
        log::warn!("[-] onionoo listed no relay that clears the port filter");
        return None;
    }

    let total = lines.len();
    shuffle(&mut lines);
    lines.truncate(want);

    log::info!(
        "[+] onionoo gave {total} usable relay address(es); trying {} of them",
        lines.len()
    );

    Some(lines)
}

pub async fn fetch(
    state: &Path,
    through: Option<std::net::SocketAddr>,
) -> (Vec<String>, &'static str) {
    log::info!(
        "[*] looking for bridges: bridgedb {}, onionoo relays {:?}",
        if matches!(relay_policy(), Relays::Only(_)) {
            "skipped"
        } else {
            "asked"
        },
        relay_policy()
    );

    let cached = read_cache(state);
    if is_towix() && through.is_none() {
        let mut out: Vec<String> = Vec::new();
        let mut fetched_via_relay = 0usize;
        if let Some((relay_host, _)) = towix_relay_parts() {
            log::info!(
                "[+] towix: optional Cloudflare Relay active ({relay_host}) — fetching fresh Tor bridges via Cloudflare Edge"
            );
            if let Ok(relay_client) = reqwest::Client::builder()
                .timeout(Duration::from_secs(10))
                .user_agent("oryvexcore/1.0")
                .no_proxy()
                .build()
            {
                let country = detect_country();
                let relay_fut = async {
                    let mut fresh = Vec::new();
                    if let Some(found) = from_settings(&relay_client, country.as_deref()).await {
                        fresh.extend(found);
                    }
                    if let Some(found) = from_builtin(&relay_client).await {
                        fresh.extend(found);
                    }
                    fresh
                };
                match tokio::time::timeout(Duration::from_secs(12), relay_fut).await {
                    Ok(fresh) if !fresh.is_empty() => {
                        fetched_via_relay = fresh.len();
                        out.extend(fresh);
                        log::info!(
                            "[+] towix: fetched {} fresh bridge(s) via Cloudflare Relay ({relay_host})",
                            fetched_via_relay
                        );
                    }
                    Ok(_) => {
                        log::warn!(
                            "[-] towix: Cloudflare Relay ({relay_host}) returned no bridges; continuing with built-in & cached bridges"
                        );
                    }
                    Err(_) => {
                        log::warn!(
                            "[-] towix: Cloudflare Relay ({relay_host}) timed out after 12s; continuing with built-in & cached bridges"
                        );
                    }
                }
            }
        }
        out.extend(crate::network_config::tor_extra_bridges());
        if let Some(entry) = cached {
            out.extend(entry.lines);
        }
        out.extend(EMBEDDED_WEBTUNNEL.iter().map(|line| (*line).to_string()));
        out.extend(EMBEDDED.iter().map(|line| (*line).to_string()));
        let out = dedup(out);
        if fetched_via_relay > 0 {
            write_cache(
                state,
                &Cached {
                    fetched: now(),
                    country: detect_country().unwrap_or_default(),
                    lines: out.clone(),
                },
            );
            return (out, "towix relay + built-in");
        }
        log::info!(
            "[+] towix: loaded {} built-in & cached bridge(s) immediately (skipping blocked bridgedb)",
            out.len()
        );
        return (out, "towix built-in");
    }
    if let Some(fresh) = cached
        .as_ref()
        .filter(|entry| now().saturating_sub(entry.fetched) < CACHE_MAX_AGE.as_secs())
    {
        log::info!(
            "[*] reusing {} bridge(s) fetched earlier",
            fresh.lines.len()
        );
        let mut out = fresh.lines.clone();
        if is_towix() {
            out.extend(EMBEDDED_WEBTUNNEL.iter().map(|line| (*line).to_string()));
            out = dedup(out);
        }
        return (out, "cache");
    }

    let client = match http_client(through) {
        Ok(client) => client,
        Err(e) => {
            log::warn!("[-] cannot build a client to fetch bridges: {e}");
            return fallback(cached);
        }
    };

    let relays = relay_policy();
    let mut country = None;
    let mut lines = Vec::new();
    let mut source = "bridgedb";

    if let Relays::Only(_) = relays {
        source = "onionoo relays";
    } else {
        log::info!("[*] asking bridgedb for bridges");
        country = detect_country();
        if let Some(code) = country.as_deref() {
            log::info!("[*] asking for bridges suited to {code} (ORYVEXCORE_TOR_COUNTRY)");
        }

        if let Some(found) = from_settings(&client, country.as_deref()).await {
            lines.extend(found);
        }
        if let Some(found) = from_builtin(&client).await {
            lines.extend(found);
        }

        if lines.is_empty() {
            log::warn!("[-] bridgedb gave nothing back");
        }
    }

    match relays {
        Relays::Off => {}
        Relays::Also(want) | Relays::Only(want) => {
            if let Some(found) = from_relays(&client, want).await {
                if !lines.is_empty() {
                    source = "bridgedb and onionoo relays";
                } else {
                    source = "onionoo relays";
                }
                lines.extend(found);
            }
        }
    }

    if is_towix() {
        lines.extend(EMBEDDED_WEBTUNNEL.iter().map(|line| (*line).to_string()));
    }
    let lines = dedup(lines);
    if lines.is_empty() {
        if through.is_none() {
            log::warn!(
                "[-] every bridge source is unreachable from here, which is what a network that \
                 blocks tor looks like. two ways past it: run --tor instead of --tor-only, which \
                 brings the tunnel up first and fetches bridges through it, or pass bridges you \
                 already have with --tor-bridge-file"
            );
        }
        return fallback(cached);
    }

    write_cache(
        state,
        &Cached {
            fetched: now(),
            country: country.unwrap_or_default(),
            lines: lines.clone(),
        },
    );

    log::info!("[+] {source} gave {} bridge(s)", lines.len());
    (lines, source)
}

fn fallback(cached: Option<Cached>) -> (Vec<String>, &'static str) {
    if let Some(stale) = cached {
        log::info!(
            "[*] falling back on {} bridge(s) from an earlier fetch",
            stale.lines.len()
        );
        let mut out = stale.lines;
        if is_towix() {
            out.extend(EMBEDDED_WEBTUNNEL.iter().map(|line| (*line).to_string()));
            out = dedup(out);
        }
        return (out, "stale cache");
    }

    log::info!("[*] falling back on the bridges built into this binary");
    let mut built_in: Vec<String> = crate::network_config::tor_extra_bridges();
    if is_towix() {
        built_in.extend(EMBEDDED_WEBTUNNEL.iter().map(|line| (*line).to_string()));
    }
    built_in.extend(EMBEDDED.iter().map(|line| (*line).to_string()));
    (dedup(built_in), "built in")
}

pub fn address_of(line: &str) -> Option<std::net::SocketAddr> {
    let mut words = line.split_whitespace();
    let mut first = words.next()?;
    if first.eq_ignore_ascii_case("bridge") {
        first = words.next()?;
    }

    let written = match transport_of(line) {
        None => first,
        Some(_) => words.next()?,
    };

    written.parse().ok()
}

pub fn webtunnel_url(line: &str) -> Option<String> {
    for token in line.split_whitespace() {
        if let Some(raw) = token
            .strip_prefix("url=")
            .or_else(|| token.strip_prefix("URL="))
        {
            let trimmed = raw.trim();
            if trimmed.starts_with("https://") || trimmed.starts_with("http://") {
                return Some(trimmed.to_string());
            }
        }
    }
    None
}

pub fn webtunnel_host_port(line: &str) -> Option<(String, u16)> {
    for token in line.split_whitespace() {
        let Some(raw) = token
            .strip_prefix("url=")
            .or_else(|| token.strip_prefix("URL="))
        else {
            continue;
        };
        let rest = raw
            .strip_prefix("https://")
            .or_else(|| raw.strip_prefix("http://"))?;
        let authority = rest.split('/').next()?.trim();
        if authority.is_empty() {
            return None;
        }
        let default_port = if raw.starts_with("http://") { 80 } else { 443 };
        if let Some(bracketed) = authority.strip_prefix('[') {
            let (host, tail) = bracketed.split_once(']')?;
            let port = tail
                .strip_prefix(':')
                .and_then(|p| p.parse::<u16>().ok())
                .unwrap_or(default_port);
            return Some((host.to_string(), port));
        }
        if let Some((host, p)) = authority.rsplit_once(':') {
            if let Ok(port) = p.parse::<u16>() {
                return Some((host.to_string(), port));
            }
        }
        return Some((authority.to_string(), default_port));
    }
    None
}

async fn probe_tcp_rtt(address: std::net::SocketAddr) -> Option<u64> {
    let started = std::time::Instant::now();
    match tokio::time::timeout(REACH_TIMEOUT, crate::egress::tcp_connect(address)).await {
        Ok(Ok(_)) => Some(started.elapsed().as_millis() as u64),
        _ => None,
    }
}

/// Strict TLS HTTP/1.1 client for WebTunnel probing: verifies X.509 certificates
/// identically to lyrebird.exe so bridges with expired or invalid TLS certificates
/// are rejected during Step 2 instead of failing inside Arti/lyrebird at 15%.
fn tls_probe_client(timeout: Duration) -> Option<reqwest::Client> {
    reqwest::Client::builder()
        .http1_only()
        .user_agent("Mozilla/5.0")
        .connect_timeout(timeout)
        .timeout(timeout)
        .redirect(reqwest::redirect::Policy::none())
        .danger_accept_invalid_certs(false)
        .no_proxy()
        .build()
        .ok()
}

/// Blackdey-style WebTunnel reachability check: sends a real HTTP/1.1 WebSocket Upgrade
/// (`Connection: Upgrade`, `Upgrade: websocket`) to the bridge's exact `url=` path and
/// accepts ONLY `HTTP/1.1 101 Switching Protocols`. Dead bridges or plain web servers
/// returning 200/301/403/404 are rejected immediately so Arti never stalls at 15%.
async fn probe_webtunnel_rtt(
    client: Option<&reqwest::Client>,
    url: String,
    host: String,
    port: u16,
    timeout: Duration,
) -> Option<u64> {
    let started = std::time::Instant::now();
    if let Some(http) = client {
        let req = http
            .get(&url)
            .header("Connection", "Upgrade")
            .header("Upgrade", "websocket")
            .header("Sec-WebSocket-Key", "dGhlIHNhbXBsZSBub25jZQ==")
            .header("Sec-WebSocket-Version", "13");
        return match tokio::time::timeout(timeout, req.send()).await {
            Ok(Ok(resp)) if resp.status() == reqwest::StatusCode::SWITCHING_PROTOCOLS => {
                Some(started.elapsed().as_millis() as u64)
            }
            _ => None,
        };
    }
    let _ = (host, port);
    None
}

pub async fn keep_reachable(
    lines: Vec<String>,
    through: Option<std::net::SocketAddr>,
) -> Vec<String> {
    if through.is_some() {
        log::info!(
            "[*] tor will dial its bridges through the tunnel, so they are not probed from here"
        );
        return lines;
    }

    // A probe from here would leave outside the upstream proxy, which tor dials its bridges
    // through, or without which it does not start.
    if crate::upstream::configured().is_some() {
        log::info!(
            "[*] tor will dial its bridges through the upstream proxy, so they are not probed from here"
        );
        return lines;
    }

    if is_towix() {
        log::info!("[*] towix: probing {} candidate Towix nodes (strict TLS + HTTP 101 verification)", lines.len());
    }

    let wt_client = tls_probe_client(REACH_TIMEOUT);
    let wt_ref = wt_client.as_ref();
    let limiter = std::sync::Arc::new(tokio::sync::Semaphore::new(16));
    let verdicts: Vec<Option<u64>> = futures::future::join_all(lines.iter().map(|line| {
        let lim = limiter.clone();
        async move {
            let _permit = lim.acquire_owned().await.ok();
            let proto = transport_of(line);
            if proto.as_deref() == Some("webtunnel") {
                return match (webtunnel_url(line), webtunnel_host_port(line)) {
                    (Some(url), Some((host, port))) => {
                        probe_webtunnel_rtt(wt_ref, url, host, port, REACH_TIMEOUT).await
                    }
                    _ => None,
                };
            }
            let skip = proto.as_deref().is_some_and(|p| UNTESTABLE.contains(&p));
            if skip {
                return Some(u64::MAX);
            }
            match address_of(line) {
                Some(address) => probe_tcp_rtt(address).await,
                None => Some(u64::MAX),
            }
        }
    }))
    .await;

    let mut answered: BTreeMap<String, usize> = BTreeMap::new();
    let mut counted: BTreeMap<String, usize> = BTreeMap::new();
    let mut fastest_wt: Option<u64> = None;
    for (line, rtt) in lines.iter().zip(&verdicts) {
        let kind = transport_of(line).unwrap_or_else(|| "vanilla".to_string());
        *counted.entry(kind.clone()).or_default() += 1;
        if let Some(ms) = *rtt {
            *answered.entry(kind.clone()).or_default() += 1;
            if kind == "webtunnel" && ms < u64::MAX {
                fastest_wt = Some(fastest_wt.map_or(ms, |cur| cur.min(ms)));
            }
        }
    }

    if is_towix() {
        let wt_total = counted.get("webtunnel").copied().unwrap_or(0);
        let wt_live = answered.get("webtunnel").copied().unwrap_or(0);
        if wt_total > 0 {
            if let Some(ms) = fastest_wt {
                log::info!(
                    "[+] towix: {wt_live}/{wt_total} Towix node(s) live (fastest {ms} ms)"
                );
            } else {
                log::warn!(
                    "[-] towix: {wt_live}/{wt_total} WebTunnel bridge(s) answered direct probe"
                );
            }
        }
    }

    for (kind, total) in &counted {
        if answered.get(kind).copied().unwrap_or(0) == 0 {
            log::warn!(
                "[-] not one of the {total} {kind} bridge(s) answered a probe; keeping them all, \
                 since the probe may be the thing at fault"
            );
        }
    }

    // Sort live lines by fastest measured RTT per transport so fastest WebTunnel bridges run first.
    let mut scored: Vec<(String, String, Option<u64>, usize)> = lines
        .into_iter()
        .zip(verdicts)
        .enumerate()
        .map(|(idx, (line, rtt))| {
            let kind = transport_of(&line).unwrap_or_else(|| "vanilla".to_string());
            (line, kind, rtt, idx)
        })
        .collect();

    scored.sort_by_key(|(_, _, rtt, idx)| (rtt.is_none(), rtt.unwrap_or(u64::MAX), *idx));

    let mut held: BTreeMap<String, usize> = BTreeMap::new();
    let mut kept = Vec::new();
    let mut dropped = 0usize;

    for (line, kind, rtt, _) in scored {
        let all_quiet = answered.get(&kind).copied().unwrap_or(0) == 0;

        if rtt.is_none() && !all_quiet {
            dropped += 1;
            continue;
        }

        let limit = if is_towix() && kind == "webtunnel" {
            KEEP_WEBTUNNEL_TOWIX
        } else {
            KEEP_PER_TRANSPORT
        };
        let seen = held.entry(kind).or_default();
        if *seen >= limit {
            continue;
        }
        *seen += 1;
        kept.push(line);
    }

    if dropped > 0 {
        log::info!("[*] {dropped} bridge(s) did not answer and were dropped");
    }

    kept
}

pub fn recall(state: &Path) -> Option<String> {
    std::fs::read_to_string(state.join(WORKED_FILE))
        .ok()
        .map(|name| name.trim().to_lowercase())
        .filter(|name| !name.is_empty())
}

pub fn remember(state: &Path, transport: &str) {
    let _ = std::fs::write(state.join(WORKED_FILE), transport);
}

pub fn recall_lines(state: &Path) -> Vec<String> {
    std::fs::read_to_string(state.join(WORKED_LINES_FILE))
        .ok()
        .map(|text| {
            text.lines()
                .map(|l| l.trim())
                .filter(|l| !l.is_empty() && !l.starts_with('#'))
                .map(|l| l.to_string())
                .collect::<Vec<_>>()
        })
        .unwrap_or_default()
}

pub fn remember_lines(state: &Path, lines: &[String]) {
    if lines.is_empty() {
        return;
    }
    let body = lines.join("\n");
    let _ = std::fs::write(state.join(WORKED_LINES_FILE), body);
}

async fn probe_line_fast(client: Option<&reqwest::Client>, line: &str) -> Option<u64> {
    let proto = transport_of(line);
    if proto.as_deref() == Some("webtunnel") {
        let url = webtunnel_url(line)?;
        let (host, port) = webtunnel_host_port(line)?;
        return probe_webtunnel_rtt(client, url, host, port, FAST_REACH_TIMEOUT).await;
    }
    if proto.as_deref().is_some_and(|p| UNTESTABLE.contains(&p)) {
        return Some(u64::MAX);
    }
    let address = address_of(line)?;
    let started = std::time::Instant::now();
    match tokio::time::timeout(FAST_REACH_TIMEOUT, crate::egress::tcp_connect(address)).await {
        Ok(Ok(_)) => Some(started.elapsed().as_millis() as u64),
        _ => None,
    }
}

/// Quickly validates previously working Towix bridge lines with real TLS verification so
/// subsequent connections skip the full 36-bridge scan and jump straight into Arti.
pub async fn quick_saved_lines(
    state: &Path,
    through: Option<std::net::SocketAddr>,
) -> Vec<String> {
    if !is_towix() || through.is_some() || crate::upstream::configured().is_some() {
        return Vec::new();
    }
    let saved = recall_lines(state);
    if saved.is_empty() {
        return Vec::new();
    }
    let wt_client = tls_probe_client(FAST_REACH_TIMEOUT);
    let wt_ref = wt_client.as_ref();
    let verdicts: Vec<Option<u64>> =
        futures::future::join_all(saved.iter().map(|line| probe_line_fast(wt_ref, line))).await;
    let mut live: Vec<(String, u64, usize)> = saved
        .into_iter()
        .zip(verdicts)
        .enumerate()
        .filter_map(|(idx, (line, rtt))| rtt.map(|ms| (line, ms, idx)))
        .collect();
    live.sort_by_key(|(_, ms, idx)| (*ms, *idx));
    live.into_iter().map(|(line, _, _)| line).collect()
}

pub fn shuffle(lines: &mut [String]) {
    use rand::RngExt;

    let mut rng = rand::rng();
    for place in (1..lines.len()).rev() {
        lines.swap(place, rng.random_range(0..=place));
    }
}

pub fn waves(plan: &Plan, first: Option<&str>) -> Vec<(String, Plan)> {
    let mut grouped: BTreeMap<String, Vec<String>> = BTreeMap::new();
    for line in &plan.lines {
        let kind = transport_of(line).unwrap_or_else(|| "vanilla".to_string());
        grouped.entry(kind).or_default().push(line.clone());
    }

    let towix = is_towix();
    let multi_wt = towix
        && grouped
            .get("webtunnel")
            .is_some_and(|lines| lines.len() > TOWIX_BATCH_SIZE);

    if grouped.len() < 2 && !multi_wt {
        return Vec::new();
    }

    let pref = preference();
    let mut names: Vec<String> = grouped.keys().cloned().collect();
    names.sort_by_key(|name| {
        let known = pref
            .iter()
            .position(|entry| entry == name)
            .unwrap_or(pref.len());
        // In Towix mode prefer whichever transport previously succeeded on this ISP (e.g. snowflake/obfs4 on PC),
        // falling back to WebTunnel first when no transport has succeeded yet.
        let tried = usize::from(!first.is_some_and(|worked| worked == name || worked.starts_with(&format!("{name}-"))));
        let force_wt = usize::from(towix && first.is_none() && name != "webtunnel");
        (tried, force_wt, known)
    });

    let mut out = Vec::new();
    for name in names {
        let Some(lines) = grouped.remove(&name) else {
            continue;
        };
        let wanted: BTreeSet<String> = std::iter::once(name.clone()).collect();
        let mut transports: Vec<Transport> = plan
            .transports
            .iter()
            .filter(|held| {
                held.protocols
                    .iter()
                    .any(|protocol| wanted.contains(protocol))
            })
            .cloned()
            .collect();
        for transport in &mut transports {
            transport
                .protocols
                .retain(|protocol| wanted.contains(protocol));
        }

        if towix && name == "webtunnel" && lines.len() > TOWIX_BATCH_SIZE {
            // Blackdey-style small focused batches (3 verified bridges each, up to 4 batches = 12 fastest)
            // so one slow or throttled guard never poisons an entire wave.
            for (idx, chunk) in lines.chunks(TOWIX_BATCH_SIZE).take(4).enumerate() {
                out.push((
                    format!("webtunnel-batch-{}", idx + 1),
                    Plan {
                        lines: chunk.to_vec(),
                        transports: transports.clone(),
                        missing: Vec::new(),
                        source: plan.source,
                    },
                ));
            }
        } else {
            out.push((
                name,
                Plan {
                    lines,
                    transports,
                    missing: Vec::new(),
                    source: plan.source,
                },
            ));
        }
    }

    // If a specific batch (e.g. webtunnel-batch-2) succeeded previously, promote it to index 0.
    if let Some(worked) = first {
        if let Some(pos) = out.iter().position(|(wave_name, _)| wave_name == worked) {
            if pos > 0 {
                let winner = out.remove(pos);
                out.insert(0, winner);
            }
        }
    }
    out
}

pub fn plan(lines: Vec<String>, source: &'static str, extra: Vec<Transport>) -> Plan {
    plan_with(lines, source, extra, discover_transports())
}

pub fn plan_with(
    lines: Vec<String>,
    source: &'static str,
    extra: Vec<Transport>,
    found: Vec<Transport>,
) -> Plan {
    let mut transports = extra;
    let mut claimed: BTreeSet<String> = transports
        .iter()
        .flat_map(|transport| transport.protocols.iter().cloned())
        .collect();

    for one in found {
        let mine: Vec<String> = one
            .protocols
            .into_iter()
            .filter(|protocol| claimed.insert(protocol.clone()))
            .collect();
        if !mine.is_empty() {
            transports.push(Transport {
                protocols: mine,
                path: one.path,
            });
        }
    }

    let mut kept = Vec::new();
    let mut missing = BTreeSet::new();
    for line in lines {
        match transport_of(&line) {
            None => kept.push(line),
            Some(protocol) if claimed.contains(&protocol) => kept.push(line),
            Some(protocol) => {
                missing.insert(protocol);
            }
        }
    }

    let used: BTreeSet<String> = kept.iter().filter_map(|line| transport_of(line)).collect();
    transports.retain(|transport| transport.protocols.iter().any(|p| used.contains(p)));
    for transport in &mut transports {
        transport
            .protocols
            .retain(|protocol| used.contains(protocol));
    }

    // WebTunnel bridge lines connect directly over their native TLS/HTTP-101 endpoints.
    // The optional Cloudflare Relay is used above for HTTPS BridgeDB / Onionoo directory fetches.

    Plan {
        lines: kept,
        transports,
        missing: missing.into_iter().collect(),
        source,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn towix_relay_wraps_directory_url_cleanly() {
        let (host, secret) = parse_towix_relay_url(
            "https://oryvex-towix-abc123.example.workers.dev/?secret=supersecretvalue1234567890abcdef"
        ).expect("parse relay url");
        assert_eq!(host, "oryvex-towix-abc123.example.workers.dev");
        assert_eq!(secret, "supersecretvalue1234567890abcdef");
        let wrapped = wrap_url_via_relay("https://bridges.torproject.org/moat/circumvention/builtin", &host, &secret);
        assert_eq!(
            wrapped,
            "https://oryvex-towix-abc123.example.workers.dev/?secret=supersecretvalue1234567890abcdef&url=https%3A%2F%2Fbridges.torproject.org%2Fmoat%2Fcircumvention%2Fbuiltin"
        );
    }

    #[test]
    fn a_bridge_line_names_the_transport_it_needs() {
        assert_eq!(
            transport_of("obfs4 1.2.3.4:443 ABCD cert=x"),
            Some("obfs4".to_string())
        );
        assert_eq!(
            transport_of("Bridge snowflake 192.0.2.3:80 2B28 url=https://example.test/"),
            Some("snowflake".to_string())
        );
        assert_eq!(
            transport_of("webtunnel [2001:db8::1]:443 ABCD"),
            Some("webtunnel".to_string())
        );
        assert_eq!(transport_of("1.2.3.4:443 ABCD"), None);
        assert_eq!(transport_of("Bridge 1.2.3.4:443 ABCD"), None);
        assert_eq!(transport_of("[2001:db8::1]:443 ABCD"), None);
        assert_eq!(transport_of(""), None);
    }

    #[test]
    fn a_bridge_is_dropped_when_nothing_can_speak_its_transport() {
        let lines = vec![
            "obfs4 1.2.3.4:443 AAAA cert=x".to_string(),
            "snowflake 192.0.2.3:80 BBBB url=https://example.test/".to_string(),
            "5.6.7.8:9001 CCCC".to_string(),
        ];
        let have = vec![Transport {
            protocols: vec!["obfs4".to_string()],
            path: PathBuf::from("/nowhere/lyrebird"),
        }];

        let plan = plan_with(lines, "test", have, Vec::new());
        assert_eq!(plan.lines.len(), 2);
        assert!(plan.lines.iter().any(|line| line.starts_with("obfs4")));
        assert!(plan.lines.iter().any(|line| line.starts_with("5.6.7.8")));
        assert_eq!(plan.missing, vec!["snowflake".to_string()]);
        assert_eq!(plan.transports.len(), 1);
        assert_eq!(plan.transports[0].protocols, vec!["obfs4".to_string()]);
    }

    #[test]
    fn a_transport_nobody_asked_for_is_not_launched() {
        let lines = vec!["5.6.7.8:9001 CCCC".to_string()];
        let have = vec![Transport {
            protocols: vec!["obfs4".to_string()],
            path: PathBuf::from("/nowhere/lyrebird"),
        }];

        let plan = plan_with(lines, "test", have, Vec::new());
        assert_eq!(plan.lines.len(), 1);
        assert!(plan.transports.is_empty());
        assert!(plan.missing.is_empty());
    }

    #[test]
    fn the_bridges_baked_into_the_binary_are_usable_lines() {
        assert!(!EMBEDDED.is_empty());
        for line in EMBEDDED {
            let protocol = transport_of(line).unwrap_or_else(|| panic!("{line}"));
            assert!(PREFERENCE.contains(&protocol.as_str()), "{protocol}");
        }
    }

    #[test]
    fn a_transport_binary_is_believed_when_it_lists_its_methods() {
        let said = "VERSION 1\n\
                    STATUS TYPE=version IMPLEMENTATION=\"lyrebird\" VERSION=\"devel\"\n\
                    CMETHOD obfs4 socks5 127.0.0.1:32927\n\
                    CMETHOD snowflake socks5 127.0.0.1:44461\n\
                    CMETHOD webtunnel socks5 127.0.0.1:42291\n\
                    CMETHODS DONE\n";

        assert_eq!(
            methods_in(said),
            vec![
                "obfs4".to_string(),
                "snowflake".to_string(),
                "webtunnel".to_string()
            ]
        );
        assert!(methods_in("VERSION 1\nCMETHODS DONE\n").is_empty());
    }

    #[test]
    fn the_preferred_transport_comes_first() {
        let mut grouped: BTreeMap<String, Vec<String>> = BTreeMap::new();
        grouped.insert("obfs4".to_string(), vec!["obfs4 a".to_string()]);
        grouped.insert("snowflake".to_string(), vec!["snowflake b".to_string()]);
        grouped.insert("zzz".to_string(), vec!["zzz c".to_string()]);

        assert_eq!(
            ordered(grouped),
            vec![
                "obfs4 a".to_string(),
                "snowflake b".to_string(),
                "zzz c".to_string()
            ]
        );
    }
}

#[cfg(test)]
mod relay_tests {
    use super::*;

    #[test]
    fn the_obvious_tor_ports_are_left_out() {
        for port in TOR_DESIGNATED_PORTS {
            let address = format!("1.2.3.4:{port}");
            assert!(
                relay_line("A".repeat(40).as_str(), &address, false).is_none(),
                "port {port} is the first thing a censor blocks"
            );
        }
    }

    #[test]
    fn a_relay_that_looks_like_a_web_server_is_kept() {
        let id = "0".repeat(40);
        assert_eq!(
            relay_line(&id, "1.2.3.4:443", true),
            Some(format!("1.2.3.4:443 {id}"))
        );
        assert_eq!(
            relay_line(&id, "1.2.3.4:80", true),
            Some(format!("1.2.3.4:80 {id}"))
        );
    }

    #[test]
    fn an_odd_port_is_only_kept_when_the_filter_is_widened() {
        let id = "0".repeat(40);
        assert!(relay_line(&id, "1.2.3.4:8443", true).is_none());
        assert!(relay_line(&id, "1.2.3.4:8443", false).is_some());
    }

    #[test]
    fn an_ipv6_relay_parses_the_same_way() {
        let id = "a".repeat(40);
        let line = relay_line(&id, "[2001:db8::1]:443", true).expect("a line");
        assert!(line.starts_with("[2001:db8::1]:443 "));
        assert!(line.ends_with(&id.to_ascii_uppercase()));
    }

    #[test]
    fn a_relay_line_reads_back_as_a_plain_bridge() {
        let id = "b".repeat(40);
        let line = relay_line(&id, "1.2.3.4:443", true).expect("a line");
        assert_eq!(transport_of(&line), None);
        assert_eq!(address_of(&line), "1.2.3.4:443".parse().ok());
    }

    #[test]
    fn a_broken_fingerprint_is_refused() {
        assert!(relay_line("short", "1.2.3.4:443", true).is_none());
        assert!(relay_line(&"z".repeat(40), "1.2.3.4:443", true).is_none());
    }

    #[test]
    fn a_malformed_address_is_refused() {
        let id = "0".repeat(40);
        assert!(relay_line(&id, "not-an-address", true).is_none());
        assert!(relay_line(&id, "1.2.3.4", true).is_none());
    }
}
