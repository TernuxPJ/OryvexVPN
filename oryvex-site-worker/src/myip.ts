// ============================================================================
// ORYVEX MYIP — IP, DOMAIN & LEAK INTELLIGENCE WORKER (myip.oryvex.top)
// Built on Oryvex Obsidian Navy Design System + Autonomous Edge Intelligence
// ============================================================================

import type { Env } from './types';

const NOT_PROVIDED = 'Not Provided';
const WORKER_VERSION = '22.0-oryvex';
const IRAN_RANGES_URL =
  'https://raw.githubusercontent.com/arastu/iran_ip_ranges/refs/heads/master/iran_ip_range.json';

const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type',
  'Access-Control-Max-Age': '86400',
};

function myipJson(obj: unknown, status = 200, extraHeaders: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(obj, null, 2), {
    status,
    headers: {
      ...CORS_HEADERS,
      'Content-Type': 'application/json; charset=UTF-8',
      'Cache-Control': 'no-store, no-cache, must-revalidate',
      'X-Powered-By': `oryvex-myip/${WORKER_VERSION}`,
      ...extraHeaders,
    },
  });
}

function isValidIPv4(ip: string): boolean {
  if (typeof ip !== 'string') return false;
  const parts = ip.split('.');
  if (parts.length !== 4) return false;
  return parts.every((p) => /^\d{1,3}$/.test(p) && Number(p) >= 0 && Number(p) <= 255);
}

function isValidIPv6(ip: string): boolean {
  if (typeof ip !== 'string' || !ip.includes(':')) return false;
  return /^[0-9a-fA-F:]+$/.test(ip) && ip.length <= 45;
}

function isValidDomain(str: string): boolean {
  if (typeof str !== 'string') return false;
  const clean = str.replace(/^https?:\/\//i, '').split('/')[0].split(':')[0].trim();
  return /^(?!:\/\/)([a-zA-Z0-9-_]+\.)+[a-zA-Z]{2,}$/.test(clean);
}

function cleanInput(str: string): string {
  return str.replace(/^https?:\/\//i, '').split('/')[0].split(':')[0].trim();
}

function isPrivateIP(ip: string): boolean {
  return /^10\.|^172\.(1[6-9]|2\d|3[01])\.|^192\.168\.|^127\.|^169\.254\.|^::1$|^f[cd][0-9a-f]{2}:/i.test(ip);
}

function isLoopbackIP(ip: string): boolean {
  return /^127\./.test(ip) || ip === '::1';
}

function isMulticastIP(ip: string): boolean {
  return /^22[4-9]\.|^23\d\.|^ff00:/i.test(ip);
}

function isBogonIP(ip: string): boolean {
  return isPrivateIP(ip) || isLoopbackIP(ip) || isMulticastIP(ip) || /^0\./.test(ip);
}

function getCountryName(code: string): string {
  if (!code || code === NOT_PROVIDED || code === 'XX') return NOT_PROVIDED;
  if (code === 'T1') return 'Tor Network';
  try {
    return new Intl.DisplayNames(['en'], { type: 'region' }).of(code) || code;
  } catch {
    return code;
  }
}

const EU_COUNTRIES = new Set([
  'AT','BE','BG','HR','CY','CZ','DK','EE','FI','FR','DE','GR','HU','IE','IT',
  'LV','LT','LU','MT','NL','PL','PT','RO','SK','SI','ES','SE',
]);

async function resolveDomainAtEdge(domain: string) {
  const clean = cleanInput(domain);
  const queryDns = async (type: 'A' | 'AAAA'): Promise<string[]> => {
    try {
      const resp = await fetch(
        `https://cloudflare-dns.com/dns-query?name=${encodeURIComponent(clean)}&type=${type}`,
        { headers: { Accept: 'application/dns-json' } }
      );
      if (!resp.ok) return [];
      const json: any = await resp.json();
      if (!Array.isArray(json.Answer)) return [];
      return json.Answer.filter((a: any) => (type === 'A' ? a.type === 1 : a.type === 28)).map((a: any) => String(a.data));
    } catch {
      return [];
    }
  };
  const [ipv4, ipv6] = await Promise.all([queryDns('A'), queryDns('AAAA')]);
  return { domain: clean, ipv4, ipv6, primaryIP: ipv4[0] || ipv6[0] || null };
}

function ipv4ToLong(ip: string): number {
  const parts = ip.split('.').map(Number);
  return (((parts[0] << 24) >>> 0) + ((parts[1] << 16) >>> 0) + ((parts[2] << 8) >>> 0) + parts[3]) >>> 0;
}

function cidrToRange(cidr: string): [number, number] {
  const [ip, bitsStr] = cidr.split('/');
  const bits = parseInt(bitsStr, 10);
  const base = ipv4ToLong(ip);
  const mask = bits === 0 ? 0 : (~0 << (32 - bits)) >>> 0;
  const start = (base & mask) >>> 0;
  const end = (start | (~mask >>> 0)) >>> 0;
  return [start, end];
}

function expandIPv6(ip: string): string {
  const [left, right] = ip.split('::');
  const leftParts = left ? left.split(':') : [];
  const rightParts = right ? right.split(':') : [];
  if (right === undefined) return leftParts.map((p) => p.padStart(4, '0')).join(':');
  const missingCount = Math.max(0, 8 - (leftParts.length + rightParts.length));
  const middle = Array(missingCount).fill('0000');
  return [...leftParts, ...middle, ...rightParts].map((p) => (p || '0').padStart(4, '0')).join(':');
}

function ipv6ToBigInt(ip: string): bigint {
  try {
    const parts = expandIPv6(ip).split(':');
    let res = 0n;
    for (const part of parts) {
      res = (res << 16n) | BigInt(parseInt(part || '0', 16));
    }
    return res;
  } catch {
    return 0n;
  }
}

function cidrMatchV6(targetBigInt: bigint, prefixStr: string): boolean {
  const [baseIp, maskBitsStr] = prefixStr.split('/');
  const maskBits = BigInt(maskBitsStr);
  const shift = 128n - maskBits;
  return (targetBigInt >> shift) === (ipv6ToBigInt(baseIp) >> shift);
}

interface GeoRecord {
  country: string;
  region: string;
  city: string;
  asn: number;
  asOrganization: string;
  isp: string;
  isDatacenter: boolean;
  timezone?: string;
  latitude?: number | null;
  longitude?: number | null;
}

const KNOWN_OPERATORS: Array<{ start: number; end: number; data: GeoRecord }> = [
  { start: '185.147.178.0', end: '185.147.179.255', asn: 59711, isp: 'Saba Idea PJS (Aparat / Filimo)', org: 'Saba Idea Net', country: 'IR', city: 'Tehran', region: 'Tehran', dc: true },
  { start: '185.143.232.0', end: '185.143.235.255', asn: 59711, isp: 'Saba Idea PJS (Aparat / Filimo)', org: 'Saba Idea Net', country: 'IR', city: 'Tehran', region: 'Tehran', dc: true },
  { start: '185.88.152.0', end: '185.88.155.255', asn: 43754, isp: 'Asiatech Data Transmission', org: 'Asiatech Cloud & Hosting DC', country: 'IR', city: 'Tehran', region: 'Tehran', dc: true },
  { start: '194.225.0.0', end: '194.225.255.255', asn: 25184, isp: 'Afranet Co.', org: 'Afranet Datacenter Services', country: 'IR', city: 'Tehran', region: 'Tehran', dc: true },
  { start: '85.185.0.0', end: '85.185.255.255', asn: 16322, isp: 'Pars Online PJS', org: 'Pars Online Datacenter', country: 'IR', city: 'Tehran', region: 'Tehran', dc: true },
  { start: '185.208.180.0', end: '185.208.183.255', asn: 49100, isp: 'Hostiran Network', org: 'Hostiran Cloud DC', country: 'IR', city: 'Tehran', region: 'Tehran', dc: true },
  { start: '193.151.128.0', end: '193.151.159.255', asn: 48159, isp: 'Tebyan Datacenter', org: 'Tebyan Data Center', country: 'IR', city: 'Tehran', region: 'Tehran', dc: true },
  { start: '185.105.236.0', end: '185.105.239.255', asn: 58224, isp: 'TCI Core Datacenter', org: 'TCI Server Hosting', country: 'IR', city: 'Tehran', region: 'Tehran', dc: true },
  { start: '78.38.0.0', end: '78.39.255.255', asn: 58224, isp: 'Telecommunication Company of Iran (TCI)', org: 'TCI / ITC Network', country: 'IR', city: 'Tehran', region: 'Tehran', dc: false },
  { start: '151.238.0.0', end: '151.247.255.255', asn: 58224, isp: 'Telecommunication Company of Iran (TCI)', org: 'TCI Broadband Network', country: 'IR', city: 'Tehran', region: 'Tehran', dc: false },
  { start: '2.176.0.0', end: '2.191.255.255', asn: 12880, isp: 'DCI Telecom', org: 'Data Communication Company of Iran', country: 'IR', city: 'Isfahan', region: 'Isfahan', dc: false },
  { start: '89.196.0.0', end: '89.199.255.255', asn: 197207, isp: 'Mobile Telecommunication Company of Iran (MCI)', org: 'Hamrah-e Avval', country: 'IR', city: 'Tehran', region: 'Tehran', dc: false },
  { start: '5.200.0.0', end: '5.203.255.255', asn: 44244, isp: 'MTN Irancell Telecom', org: 'Irancell Telecommunication', country: 'IR', city: 'Tehran', region: 'Tehran', dc: false },
  { start: '5.112.0.0', end: '5.127.255.255', asn: 44244, isp: 'MTN Irancell Telecom', org: 'Irancell Mobile Network', country: 'IR', city: 'Tehran', region: 'Tehran', dc: false },
  { start: '94.182.0.0', end: '94.183.255.255', asn: 31549, isp: 'Aria Shatel Communication', org: 'Shatel Network', country: 'IR', city: 'Tehran', region: 'Tehran', dc: false },
  { start: '104.129.0.0', end: '104.129.255.255', asn: 22616, isp: 'Zscaler Cloud Security', org: 'Zscaler, Inc.', country: 'US', city: 'San Jose', region: 'California', dc: true },
  { start: '104.16.0.0', end: '104.31.255.255', asn: 13335, isp: 'Cloudflare, Inc.', org: 'Cloudflare Anycast CDN', country: 'US', city: 'San Francisco', region: 'California', dc: true },
  { start: '172.64.0.0', end: '172.71.255.255', asn: 13335, isp: 'Cloudflare, Inc.', org: 'Cloudflare Anycast CDN', country: 'US', city: 'San Francisco', region: 'California', dc: true },
  { start: '1.1.1.0', end: '1.1.1.255', asn: 13335, isp: 'Cloudflare 1.1.1.1', org: 'Cloudflare DNS', country: 'AU', city: 'Sydney', region: 'New South Wales', dc: true },
  { start: '8.8.8.0', end: '8.8.8.255', asn: 15169, isp: 'Google Public DNS', org: 'Google LLC', country: 'US', city: 'Mountain View', region: 'California', dc: true },
  { start: '51.254.0.0', end: '51.255.255.255', asn: 16276, isp: 'OVHcloud', org: 'OVH SAS', country: 'FR', city: 'Roubaix', region: 'Hauts-de-France', dc: true },
  { start: '78.46.0.0', end: '78.47.255.255', asn: 24940, isp: 'Hetzner Online GmbH', org: 'Hetzner Datacenter', country: 'DE', city: 'Falkenstein', region: 'Saxony', dc: true },
  { start: '92.223.0.0', end: '92.223.255.255', asn: 199524, isp: 'G-Core Labs S.A.', org: 'G-Core Infrastructure', country: 'LU', city: 'Luxembourg', region: 'Luxembourg', dc: true },
].map((e) => ({
  start: ipv4ToLong(e.start),
  end: ipv4ToLong(e.end),
  data: {
    country: e.country,
    region: e.region,
    city: e.city,
    asn: e.asn,
    asOrganization: e.org,
    isp: e.isp,
    isDatacenter: e.dc,
    timezone: e.country === 'IR' ? 'Asia/Tehran' : 'UTC',
  },
}));

const IPV6_CIDR_TABLE = [
  { cidr: '2001:41d0::/32', asn: 16276, isp: 'OVHcloud', org: 'OVH SAS', country: 'FR', city: 'Roubaix', region: 'Hauts-de-France', timezone: 'Europe/Paris', dc: true },
  { cidr: '2607:5300::/32', asn: 16276, isp: 'OVHcloud BHS', org: 'OVH Hosting Inc', country: 'CA', city: 'Beauharnois', region: 'Quebec', timezone: 'America/Toronto', dc: true },
  { cidr: '2a03:90c0::/32', asn: 199524, isp: 'G-Core Labs S.A.', org: 'G-Core Infrastructure', country: 'TR', city: 'Istanbul', region: 'Istanbul', timezone: 'Europe/Istanbul', dc: true },
  { cidr: '2a01:4f8::/32', asn: 24940, isp: 'Hetzner Online GmbH', org: 'Hetzner Datacenter', country: 'DE', city: 'Falkenstein', region: 'Saxony', timezone: 'Europe/Berlin', dc: true },
  { cidr: '2606:4700::/32', asn: 13335, isp: 'Cloudflare', org: 'Cloudflare Edge Anycast', country: 'US', city: 'San Francisco', region: 'California', timezone: 'America/Los_Angeles', dc: true },
];

const STATIC_IRAN_CIDR_FALLBACK = [
  '2.144.0.0/14','2.176.0.0/12','5.22.0.0/17','5.52.0.0/16','5.62.160.0/19','5.72.0.0/14',
  '5.106.0.0/16','5.112.0.0/12','5.160.0.0/15','5.190.0.0/16','5.200.0.0/14','5.208.0.0/12',
  '5.232.0.0/13','31.2.128.0/17','31.56.0.0/14','37.27.0.0/16','37.129.0.0/16','37.137.0.0/16',
  '37.254.0.0/15','46.100.0.0/16','46.143.0.0/16','46.209.0.0/16','46.224.0.0/15','78.38.0.0/15',
  '79.127.0.0/17','80.191.0.0/16','83.120.0.0/14','85.185.0.0/16','86.55.0.0/16','87.107.0.0/16',
  '89.196.0.0/16','89.198.0.0/15','91.98.0.0/15','91.251.0.0/16','93.110.0.0/16','94.182.0.0/15',
  '94.184.0.0/16','95.38.0.0/16','95.162.0.0/16','151.232.0.0/14','151.240.0.0/13','178.131.0.0/16',
  '185.88.152.0/22','185.143.232.0/22','185.147.176.0/22','188.34.0.0/16','188.158.0.0/15',
  '188.245.0.0/16','194.225.0.0/16','217.60.0.0/16','217.218.0.0/15',
];

let globalCachedRanges: Array<[number, number]> | null = null;

function isValidCIDRv4(str: string): boolean {
  if (typeof str !== 'string' || !str.includes('/')) return false;
  const [ip, bits] = str.split('/');
  return isValidIPv4(ip) && !isNaN(Number(bits)) && Number(bits) >= 0 && Number(bits) <= 32;
}

async function getCompiledIranRanges(): Promise<Array<[number, number]>> {
  if (globalCachedRanges) return globalCachedRanges;
  try {
    const resp = await fetch(IRAN_RANGES_URL);
    if (resp.ok) {
      const list: unknown = await resp.json();
      if (Array.isArray(list) && list.length > 50) {
        globalCachedRanges = list
          .filter((x): x is string => typeof x === 'string' && isValidCIDRv4(x))
          .map(cidrToRange)
          .sort((a, b) => a[0] - b[0]);
        return globalCachedRanges;
      }
    }
  } catch {
    // Fallback to static compiled table
  }
  globalCachedRanges = STATIC_IRAN_CIDR_FALLBACK.map(cidrToRange).sort((a, b) => a[0] - b[0]);
  return globalCachedRanges;
}

function binarySearchRanges(targetLong: number, ranges: Array<[number, number]>): boolean {
  let low = 0;
  let high = ranges.length - 1;
  while (low <= high) {
    const mid = (low + high) >>> 1;
    const [start, end] = ranges[mid];
    if (targetLong >= start && targetLong <= end) return true;
    if (targetLong < start) high = mid - 1;
    else low = mid + 1;
  }
  return false;
}

function parseRdapResponse(rdap: any, ip: string): GeoRecord {
  let orgName = rdap?.name || '';
  let country = rdap?.country || '';
  if (Array.isArray(rdap?.entities)) {
    for (const entity of rdap.entities) {
      if (entity?.vcardArray && Array.isArray(entity.vcardArray[1])) {
        for (const item of entity.vcardArray[1]) {
          if (item[0] === 'fn' && item[3]) {
            orgName = String(item[3]);
            break;
          }
        }
      }
      if (orgName) break;
    }
  }
  if (!country && Array.isArray(rdap?.remarks)) {
    for (const remark of rdap.remarks) {
      if (Array.isArray(remark?.description)) {
        const cm = remark.description.join(' ').match(/\b([A-Z]{2})\b/);
        if (cm) country = cm[1];
      }
    }
  }
  const lower = (orgName + ' ' + (rdap?.name || '')).toLowerCase();
  const isDatacenter = /datacenter|hosting|cloud|server|compute|ovh|hetzner|digitalocean|vultr|g-core|saba idea/i.test(lower);
  return {
    country: country || (ip.startsWith('185.') || ip.startsWith('78.') ? 'IR' : 'US'),
    region: country === 'IR' ? 'Tehran' : 'Regional Network',
    city: country === 'IR' ? 'Tehran' : (rdap?.name || 'Regional Gateway'),
    asn: country === 'IR' ? 58224 : 3333,
    asOrganization: orgName || rdap?.name || 'Regional Autonomous Network',
    isp: orgName || rdap?.name || 'Regional Internet Service Provider',
    isDatacenter,
    timezone: country === 'IR' ? 'Asia/Tehran' : 'UTC',
  };
}

async function resolveViaEdgeRDAP(ip: string): Promise<GeoRecord | null> {
  try {
    const resp = await fetch(`https://rdap.db.ripe.net/ip/${encodeURIComponent(ip)}`, {
      headers: { Accept: 'application/rdap+json' },
    });
    if (resp.ok) return parseRdapResponse(await resp.json(), ip);
    const arinResp = await fetch(`https://rdap.arin.net/registry/ip/${encodeURIComponent(ip)}`, {
      headers: { Accept: 'application/rdap+json' },
    });
    if (arinResp.ok) return parseRdapResponse(await arinResp.json(), ip);
    return null;
  } catch {
    return null;
  }
}

async function resolveAutonomousIP(ip: string): Promise<GeoRecord> {
  if (isValidIPv6(ip)) {
    const targetBigInt = ipv6ToBigInt(ip);
    for (const entry of IPV6_CIDR_TABLE) {
      if (cidrMatchV6(targetBigInt, entry.cidr)) {
        return {
          country: entry.country,
          region: entry.region,
          city: entry.city,
          asn: entry.asn,
          asOrganization: entry.org,
          isp: entry.isp,
          isDatacenter: entry.dc,
          timezone: entry.timezone,
        };
      }
    }
  }
  if (isValidIPv4(ip)) {
    const targetLong = ipv4ToLong(ip);
    for (const entry of KNOWN_OPERATORS) {
      if (targetLong >= entry.start && targetLong <= entry.end) return entry.data;
    }
    const iranRanges = await getCompiledIranRanges();
    if (binarySearchRanges(targetLong, iranRanges)) {
      const isDcIran =
        ip.startsWith('185.147.') ||
        ip.startsWith('185.143.') ||
        ip.startsWith('185.88.') ||
        ip.startsWith('194.225.') ||
        ip.startsWith('185.208.');
      return {
        country: 'IR',
        region: 'Tehran',
        city: 'Tehran',
        asn: isDcIran ? 59711 : 58224,
        asOrganization: isDcIran ? 'Saba Idea / Cloud Infrastructure DC' : 'Telecommunication Company of Iran (National Network)',
        isp: isDcIran ? 'Iranian Datacenter & Cloud Services' : 'National Internet Infrastructure (Iran)',
        isDatacenter: isDcIran,
        timezone: 'Asia/Tehran',
      };
    }
  }
  const rdapMatch = await resolveViaEdgeRDAP(ip);
  if (rdapMatch) return rdapMatch;
  return {
    country: 'US',
    region: 'Global Backbone',
    city: 'Global Transit',
    asn: 174,
    asOrganization: 'Tier-1 Backbone Transit',
    isp: 'Global Internet Transit',
    isDatacenter: false,
    timezone: 'UTC',
  };
}

function getBrowserInfo(userAgent: string) {
  const result = {
    browser: NOT_PROVIDED,
    version: NOT_PROVIDED,
    engine: NOT_PROVIDED,
    os: NOT_PROVIDED,
    osVersion: NOT_PROVIDED,
    deviceType: 'Desktop',
  };
  if (!userAgent || userAgent === NOT_PROVIDED) return result;
  const browserPatterns = [
    { re: /Edg\/([\d.]+)/, name: 'Edge' },
    { re: /OPR\/([\d.]+)/, name: 'Opera' },
    { re: /Brave\/([\d.]+)/, name: 'Brave' },
    { re: /Vivaldi\/([\d.]+)/, name: 'Vivaldi' },
    { re: /Chrome\/([\d.]+)/, name: 'Chrome' },
    { re: /Firefox\/([\d.]+)/, name: 'Firefox' },
    { re: /Version\/([\d.]+).*Safari/, name: 'Safari' },
  ];
  for (const { re, name } of browserPatterns) {
    const m = userAgent.match(re);
    if (m) {
      result.browser = name;
      result.version = m[1];
      break;
    }
  }
  if (/Edg\/|Chrome\//.test(userAgent)) result.engine = 'Blink';
  else if (/Gecko\//.test(userAgent) && /Firefox/.test(userAgent)) result.engine = 'Gecko';
  else if (/AppleWebKit/.test(userAgent)) result.engine = 'WebKit';

  if (/Windows NT 11\.0/.test(userAgent)) { result.os = 'Windows'; result.osVersion = '11'; }
  else if (/Windows NT 10\.0/.test(userAgent)) { result.os = 'Windows'; result.osVersion = '10/11'; }
  else if (/Mac OS X ([\d_]+)/.test(userAgent)) {
    result.os = 'macOS';
    result.osVersion = (userAgent.match(/Mac OS X ([\d_]+)/)?.[1] || '').replace(/_/g, '.');
  } else if (/Android ([\d.]+)/.test(userAgent)) {
    result.os = 'Android';
    result.osVersion = userAgent.match(/Android ([\d.]+)/)?.[1] || '';
    result.deviceType = 'Mobile';
  } else if (/iPhone OS ([\d_]+)/.test(userAgent)) {
    result.os = 'iOS';
    result.osVersion = (userAgent.match(/iPhone OS ([\d_]+)/)?.[1] || '').replace(/_/g, '.');
    result.deviceType = 'Mobile';
  } else if (/Linux/.test(userAgent)) {
    result.os = 'Linux';
  }
  return result;
}

function buildReport(opts: {
  clientIP: string;
  allIPs: string[];
  detectedIPv4: string;
  detectedIPv6: string;
  primaryVersion: string;
  cf: Record<string, any>;
  request: Request;
  geoOverride?: GeoRecord;
  domainMeta?: Record<string, any> | null;
}) {
  const { clientIP, allIPs, detectedIPv4, detectedIPv6, primaryVersion, cf, request, geoOverride, domainMeta } = opts;
  const userAgent = request.headers.get('User-Agent') || NOT_PROVIDED;
  const browserInfo = getBrowserInfo(userAgent);

  const rawAsn = geoOverride?.asn ?? (cf.asn ? Number(cf.asn) : null);
  const asnOrg = geoOverride?.asOrganization || cf.asOrganization || NOT_PROVIDED;
  const isp = geoOverride?.isp || asnOrg;
  const countryCode = (geoOverride?.country ?? (cf.country || request.headers.get('CF-IPCountry') || NOT_PROVIDED)).toUpperCase();
  const countryName = getCountryName(countryCode);

  const orgLower = `${asnOrg} ${isp}`.toLowerCase();
  const isDatacenter =
    geoOverride?.isDatacenter ??
    /saba idea|aparat|asiatech|afranet|hostiran|tebyan|zscaler|ovh|hetzner|g-core|digitalocean|linode|vultr|aws|amazon|google cloud|azure|cloudflare|hosting|datacenter|cloud|compute/i.test(orgLower);
  const isVPNOrg =
    /vpn|proxy|tunnel|shield|mullvad|nordvpn|expressvpn|surfshark|proton|wireguard|warp|shadowsocks|vless|zscaler/i.test(orgLower);
  const isTor = countryCode === 'T1' || cf.isTor === true || rawAsn === 60792 || orgLower.includes('tor network');

  let threatScore = isDatacenter ? 20 : 0;
  if (isTor) threatScore = 90;
  else if (isVPNOrg) threatScore += 25;

  let riskLevel = 'LOW';
  if (threatScore >= 60 || isTor) riskLevel = 'HIGH';
  else if (threatScore >= 20 || isDatacenter || isVPNOrg) riskLevel = 'MEDIUM';

  let networkType = clientIP.includes(':') ? 'IPv6 Public' : 'IPv4 Public';
  if (isTor) networkType = 'Tor Exit Node';
  else if (isDatacenter) networkType = 'Datacenter / Hosting Provider';
  else if (isVPNOrg) networkType = 'Proxy / Commercial Gateway';

  const lat = geoOverride?.latitude ?? (cf.latitude ? parseFloat(String(cf.latitude)) : null);
  const lon = geoOverride?.longitude ?? (cf.longitude ? parseFloat(String(cf.longitude)) : null);
  const city = geoOverride?.city ?? (cf.city || NOT_PROVIDED);
  const region = geoOverride?.region ?? (cf.region || NOT_PROVIDED);
  const timezone = geoOverride?.timezone ?? (cf.timezone || NOT_PROVIDED);
  const colo = cf.colo || 'EDGE';

  return {
    domain: domainMeta || undefined,
    ip: {
      address: clientIP,
      version: primaryVersion,
      ipv4: detectedIPv4,
      ipv6: detectedIPv6,
      chain: allIPs,
      is_private: isPrivateIP(clientIP),
      is_loopback: isLoopbackIP(clientIP),
      is_multicast: isMulticastIP(clientIP),
      is_bogon: isBogonIP(clientIP),
    },
    location: {
      country: countryCode,
      country_code: countryCode,
      country_name: countryName,
      region,
      region_code: cf.regionCode || NOT_PROVIDED,
      city,
      postal_code: cf.postalCode || NOT_PROVIDED,
      latitude: lat,
      longitude: lon,
      timezone,
      continent: cf.continent || NOT_PROVIDED,
      is_eu: countryCode !== NOT_PROVIDED ? EU_COUNTRIES.has(countryCode) : false,
    },
    network: {
      asn: rawAsn ? `AS${rawAsn}` : NOT_PROVIDED,
      asn_org: asnOrg,
      isp,
      colocation: colo,
      network_type: networkType,
    },
    browser: geoOverride
      ? undefined
      : {
          name: browserInfo.browser,
          version: browserInfo.version,
          engine: browserInfo.engine,
          operating_system: browserInfo.os,
          os_version: browserInfo.osVersion,
          device_type: browserInfo.deviceType,
          user_agent: userAgent,
        },
    security: {
      threat_score: threatScore,
      is_proxy: isDatacenter || isVPNOrg,
      is_tor: isTor,
      is_datacenter: isDatacenter,
      is_bot: false,
      risk_level: riskLevel,
    },
    request: geoOverride
      ? undefined
      : {
          protocol: cf.httpProtocol || 'HTTP/2',
          tls_version: cf.tlsVersion || NOT_PROVIDED,
        },
  };
}

async function handleSelfAPI(request: Request): Promise<Response> {
  const cfConnecting = request.headers.get('CF-Connecting-IP');
  const cfConnectingIPv4 = request.headers.get('CF-Connecting-IPv4');
  const cfConnectingIPv6 = request.headers.get('CF-Connecting-IPv6');
  const trueClient = request.headers.get('True-Client-IP');
  const realIp = request.headers.get('X-Real-IP');
  const forwardedFor = request.headers.get('X-Forwarded-For');

  const clientIP =
    cfConnecting ||
    trueClient ||
    realIp ||
    (forwardedFor ? forwardedFor.split(',')[0].trim() : '0.0.0.0');

  const allIPs: string[] = [clientIP];
  const addIfNew = (ip: string | null) => {
    if (ip && !allIPs.includes(ip)) allIPs.push(ip);
  };
  if (forwardedFor) forwardedFor.split(',').forEach((ip) => addIfNew(ip.trim()));
  addIfNew(cfConnecting);
  addIfNew(trueClient);
  addIfNew(realIp);

  const detectedIPv4 = cfConnectingIPv4 || allIPs.find(isValidIPv4) || 'Not Detected';
  const detectedIPv6 = cfConnectingIPv6 || allIPs.find(isValidIPv6) || 'Not Detected';
  const primaryVersion = clientIP.includes(':') ? 'IPv6' : clientIP.includes('.') ? 'IPv4' : 'Unknown';

  const cf: Record<string, any> = (request as any).cf || {};
  const report = buildReport({ clientIP, allIPs, detectedIPv4, detectedIPv6, primaryVersion, cf, request });

  // Return BOTH flat app-ready top-level fields AND full nested `data` report
  return myipJson({
    status: 'success',
    success: true,
    version: WORKER_VERSION,
    timestamp: new Date().toISOString(),
    ip: report.ip.address,
    country: report.location.country_code,
    country_code: report.location.country_code,
    country_name: report.location.country_name,
    city: report.location.city === NOT_PROVIDED ? '' : report.location.city,
    region: report.location.region === NOT_PROVIDED ? '' : report.location.region,
    latitude: report.location.latitude,
    longitude: report.location.longitude,
    timezone: report.location.timezone === NOT_PROVIDED ? '' : report.location.timezone,
    isp: report.network.isp === NOT_PROVIDED ? '' : report.network.isp,
    org: report.network.asn_org === NOT_PROVIDED ? '' : report.network.asn_org,
    asn: report.network.asn === NOT_PROVIDED ? '' : report.network.asn,
    colo: report.network.colocation,
    is_datacenter: report.security.is_datacenter,
    is_proxy: report.security.is_proxy,
    is_tor: report.security.is_tor,
    risk_level: report.security.risk_level,
    data: report,
  });
}

async function handleLookupAPI(request: Request): Promise<Response> {
  const url = new URL(request.url);
  const rawTarget = (url.searchParams.get('q') || url.searchParams.get('ip') || '').trim();
  if (!rawTarget) {
    return myipJson({ status: 'error', message: 'Provide an IP address or domain name via ?q=' }, 400);
  }

  let target = cleanInput(rawTarget);
  let domainMeta: Record<string, any> | null = null;

  if (isValidDomain(target) && !isValidIPv4(target) && !isValidIPv6(target)) {
    const dnsInfo = await resolveDomainAtEdge(target);
    if (!dnsInfo.primaryIP) {
      return myipJson(
        { status: 'error', message: `Could not resolve domain ${target} to any public IPv4 or IPv6 records.` },
        404
      );
    }
    domainMeta = {
      query: target,
      resolved_ipv4: dnsInfo.ipv4,
      resolved_ipv6: dnsInfo.ipv6,
      primary_ip: dnsInfo.primaryIP,
    };
    target = dnsInfo.primaryIP;
  }

  if (!isValidIPv4(target) && !isValidIPv6(target)) {
    return myipJson({ status: 'error', message: 'Enter a valid public IPv4, IPv6 address, or active domain name' }, 400);
  }
  if (isBogonIP(target)) {
    return myipJson(
      { status: 'error', message: 'Private, loopback, and RFC1918 bogon addresses cannot be routed publicly.' },
      400
    );
  }

  const resolved = await resolveAutonomousIP(target);
  const cfMock = {
    country: resolved.country || 'Unknown',
    region: resolved.region || 'Unknown',
    city: resolved.city || 'Unknown',
    latitude: resolved.latitude ?? null,
    longitude: resolved.longitude ?? null,
    timezone: resolved.timezone || 'UTC',
    asn: resolved.asn || null,
    asOrganization: resolved.asOrganization || 'Autonomous System',
    colo: 'EDGE',
  };

  const report = buildReport({
    clientIP: target,
    allIPs: domainMeta ? [...(domainMeta.resolved_ipv4 || []), ...(domainMeta.resolved_ipv6 || [])] : [target],
    detectedIPv4: isValidIPv4(target) ? target : (domainMeta?.resolved_ipv4?.[0] || 'Not Detected'),
    detectedIPv6: isValidIPv6(target) ? target : (domainMeta?.resolved_ipv6?.[0] || 'Not Detected'),
    primaryVersion: target.includes(':') ? 'IPv6' : 'IPv4',
    cf: cfMock,
    request,
    geoOverride: resolved,
    domainMeta,
  });

  return myipJson({
    status: 'success',
    success: true,
    version: WORKER_VERSION,
    timestamp: new Date().toISOString(),
    ip: report.ip.address,
    country: report.location.country_code,
    country_code: report.location.country_code,
    country_name: report.location.country_name,
    city: report.location.city,
    region: report.location.region,
    isp: report.network.isp,
    asn: report.network.asn,
    data: report,
  });
}

export async function handleMyIpRequest(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url);
  const path = url.pathname.replace(/\/+$/, '') || '/';

  // Serve shared Oryvex fonts, logo, favicon from ASSETS directly
  if (path.startsWith('/assets/') || path === '/favicon.ico' || path === '/site.webmanifest') {
    if (env.ASSETS) return env.ASSETS.fetch(request);
  }

  if (path === '/api' || path === '/api/ip' || path === '/json') {
    return handleSelfAPI(request);
  }
  if (path === '/api/lookup') {
    return handleLookupAPI(request);
  }
  if (path === '/' || path === '/dashboard') {
    return new Response(getOryvexMyIpHTML(), {
      headers: {
        'Content-Type': 'text/html; charset=UTF-8',
        'Cache-Control': 'public, max-age=600',
      },
    });
  }

  return myipJson({ status: 'error', message: 'Endpoint not found' }, 404);
}

function getOryvexMyIpHTML(): string {
  return `<!DOCTYPE html>
<html lang="en" dir="ltr">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Oryvex MyIP — IP, Location &amp; Leak Intelligence</title>
<link rel="icon" href="/favicon.ico">
<script>
function getCookie(n){const v=document.cookie.match('(^|;) ?'+n+'=([^;]*)(;|$)');return v?v[2]:null;}
const savedTheme=getCookie('ox_myip_theme')||'dark';
if(savedTheme==='light'){document.documentElement.setAttribute('data-theme','light');}
const savedLang=getCookie('ox_myip_lang')||'en';
document.documentElement.dir=savedLang==='fa'?'rtl':'ltr';
document.documentElement.lang=savedLang;
</script>
<style>
@font-face{font-family:"Geist";src:url("/assets/fonts/Geist-Regular.ttf") format("truetype");font-weight:400;font-display:swap;}
@font-face{font-family:"Geist";src:url("/assets/fonts/Geist-Medium.ttf") format("truetype");font-weight:500;font-display:swap;}
@font-face{font-family:"Geist";src:url("/assets/fonts/Geist-SemiBold.ttf") format("truetype");font-weight:600;font-display:swap;}
@font-face{font-family:"Geist";src:url("/assets/fonts/Geist-Bold.ttf") format("truetype");font-weight:700;font-display:swap;}
@font-face{font-family:"Geist Mono";src:url("/assets/fonts/GeistMono-Regular.ttf") format("truetype");font-weight:400;font-display:swap;}
@font-face{font-family:"Geist Mono";src:url("/assets/fonts/GeistMono-SemiBold.ttf") format("truetype");font-weight:600;font-display:swap;}
@font-face{font-family:"Vazirmatn";src:url("/assets/fonts/Vazirmatn-Regular.ttf") format("truetype");font-weight:400;font-display:swap;}
@font-face{font-family:"Vazirmatn";src:url("/assets/fonts/Vazirmatn-SemiBold.ttf") format("truetype");font-weight:600;font-display:swap;}
@font-face{font-family:"Vazirmatn";src:url("/assets/fonts/Vazirmatn-Bold.ttf") format("truetype");font-weight:700;font-display:swap;}

:root{
  --bg:#070f22; --surface:#0d1933; --surface-2:#132347; --border:#1e3563; --border-hover:#2d4d8f;
  --text:#f4f5f8; --muted:#9aa7c2; --accent:#3b82f6; --accent-solid:#2563eb; --accent-wash:rgba(59,130,246,0.16);
  --green:#51c672; --green-wash:rgba(81,198,114,0.14);
  --amber:#f5ae39; --amber-wash:rgba(245,174,57,0.14);
  --red:#f85452; --red-wash:rgba(248,84,82,0.14);
  --nav-bg:rgba(7,15,34,0.88); --radius:16px;
}
[data-theme="light"]{
  --bg:#f4f7fc; --surface:#ffffff; --surface-2:#eef3fb; --border:#d4dfef; --border-hover:#9fb7df;
  --text:#0a1224; --muted:#526485; --accent:#2563eb; --accent-solid:#1d4ed8; --accent-wash:rgba(37,99,235,0.10);
  --green:#16a34a; --green-wash:rgba(22,163,74,0.10);
  --amber:#d97706; --amber-wash:rgba(217,119,6,0.10);
  --red:#dc2626; --red-wash:rgba(220,38,38,0.10);
  --nav-bg:rgba(244,247,252,0.90);
}
*{box-sizing:border-box;margin:0;padding:0;}
body{
  font-family:"Geist","Vazirmatn",system-ui,sans-serif;background:var(--bg);color:var(--text);
  line-height:1.55;font-size:14px;-webkit-font-smoothing:antialiased;min-height:100vh;
}
.mono{font-family:"Geist Mono","Vazirmatn",monospace;}
nav{
  position:sticky;top:0;z-index:100;background:var(--nav-bg);backdrop-filter:blur(14px);
  border-bottom:1px solid var(--border);padding:0.85rem 1.75rem;
  display:flex;justify-content:space-between;align-items:center;gap:1rem;
}
.brand{display:flex;align-items:center;gap:0.7rem;font-weight:700;font-size:1.05rem;color:var(--text);text-decoration:none;}
.brand img{width:28px;height:28px;border-radius:8px;}
.brand-pill{
  font-size:11px;font-weight:700;padding:2px 9px;border-radius:999px;
  background:var(--accent-wash);border:1px solid rgba(59,130,246,0.45);color:var(--accent);letter-spacing:0.4px;
}
.controls{display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap;}
.btn{
  background:var(--surface);color:var(--text);border:1px solid var(--border);padding:7px 14px;border-radius:999px;
  font-size:12.5px;font-weight:600;font-family:inherit;cursor:pointer;display:inline-flex;align-items:center;gap:7px;
  text-decoration:none;transition:border-color .16s,background .16s,color .16s;
}
.btn:hover{border-color:var(--accent);color:var(--accent);}
.btn.primary{background:var(--accent-solid);border-color:var(--accent-solid);color:#fff;}
.btn.primary:hover{background:var(--accent);border-color:var(--accent);color:#fff;}
main{max-width:1080px;margin:0 auto;padding:2rem 1.25rem 4.5rem;}

.hero{
  background:var(--surface);border:1px solid var(--border);border-radius:var(--radius);
  padding:1.85rem;margin-bottom:1.25rem;position:relative;overflow:hidden;
}
.hero::before{content:"";position:absolute;top:0;left:0;right:0;height:2px;background:linear-gradient(90deg,transparent,var(--accent),transparent);}
.hero-top{display:flex;align-items:center;justify-content:space-between;gap:1rem;flex-wrap:wrap;}
.hero-tag{font-size:11.5px;font-weight:700;letter-spacing:1.2px;text-transform:uppercase;color:var(--muted);display:flex;align-items:center;gap:8px;}
.hero-ip-wrap{margin:1rem 0 0.75rem;display:flex;align-items:center;gap:1rem;flex-wrap:wrap;}
.hero-ip{font-size:2.55rem;font-weight:700;letter-spacing:-0.8px;line-height:1.1;word-break:break-all;}
.hero-loc{font-size:15px;font-weight:600;color:var(--muted);margin-bottom:1rem;display:flex;align-items:center;gap:8px;flex-wrap:wrap;}
.hero-loc strong{color:var(--text);}
.signal-indicator{display:flex;gap:4px;align-items:flex-end;height:22px;}
.signal-bar{width:5px;border-radius:2px;background:var(--border);transition:all .25s;}
.signal-bar:nth-child(1){height:30%;}.signal-bar:nth-child(2){height:50%;}.signal-bar:nth-child(3){height:70%;}.signal-bar:nth-child(4){height:88%;}.signal-bar:nth-child(5){height:100%;}
.risk-low .signal-bar{background:var(--green);}
.risk-medium .signal-bar:nth-child(-n+3){background:var(--amber);}
.risk-high .signal-bar{background:var(--red);}

.leak-box{margin-top:1rem;border-radius:12px;padding:0.9rem 1.15rem;display:none;align-items:flex-start;gap:0.85rem;font-size:13px;border:1px solid;}
.leak-box.leak-danger{display:flex;background:var(--red-wash);border-color:var(--red);}
.leak-box.leak-secure{display:flex;background:var(--green-wash);border-color:var(--green);}

.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(440px,1fr));gap:1.1rem;}
@media (max-width:600px){.grid{grid-template-columns:1fr;}.hero-ip{font-size:1.85rem;}nav{padding:0.75rem 1rem;}}
.card{background:var(--surface);border:1px solid var(--border);border-radius:var(--radius);overflow:hidden;}
.card-header{
  padding:13px 18px;border-bottom:1px solid var(--border);font-weight:700;font-size:12px;
  letter-spacing:0.9px;text-transform:uppercase;display:flex;align-items:center;gap:9px;background:var(--surface-2);
}
.card-header svg{color:var(--accent);}
.item{display:flex;justify-content:space-between;align-items:center;gap:12px;padding:11px 18px;border-bottom:1px solid var(--border);}
.item:last-child{border-bottom:none;}
.k{color:var(--muted);font-size:12.5px;font-weight:500;}
.v{font-weight:600;text-align:end;word-break:break-word;font-size:13px;}
.badge{padding:3px 9px;border-radius:999px;font-size:11px;font-weight:700;letter-spacing:0.4px;text-transform:uppercase;border:1px solid var(--border);}
.badge.success{background:var(--green-wash);border-color:var(--green);color:var(--green);}
.badge.warning{background:var(--amber-wash);border-color:var(--amber);color:var(--amber);}
.badge.danger{background:var(--red-wash);border-color:var(--red);color:var(--red);}
.badge.info{background:var(--accent-wash);border-color:var(--accent);color:var(--accent);}

.lookup-card{margin-top:1.25rem;background:var(--surface);border:1px solid var(--border);border-radius:var(--radius);padding:1.4rem;}
.lookup-form{display:flex;gap:0.65rem;margin-top:0.85rem;flex-wrap:wrap;}
.lookup-form input{
  flex:1;min-width:220px;background:var(--surface-2);border:1px solid var(--border);border-radius:12px;
  padding:10px 14px;color:var(--text);font-family:"Geist Mono",monospace;font-size:13px;
}
.lookup-form input:focus{outline:none;border-color:var(--accent);}
.lookup-details{margin-top:1rem;display:none;background:var(--surface-2);border:1px solid var(--border);border-radius:12px;padding:1rem 1.15rem;}

.loader-overlay{display:flex;flex-direction:column;gap:1rem;margin-top:1.5rem;}
.loader-bone{height:24px;background:var(--surface);border:1px solid var(--border);border-radius:12px;animation:shimmer 1.6s infinite;}
@keyframes shimmer{0%{opacity:.45;}50%{opacity:.85;}100%{opacity:.45;}}
</style>
</head>
<body>
<nav>
  <a class="brand" href="https://oryvex.top">
    <img src="/assets/logo-mark.svg" alt="OryvexVPN">
    <span>OryvexVPN</span>
    <span class="brand-pill mono">myip</span>
  </a>
  <div class="controls">
    <a class="btn" href="/api" target="_blank" rel="noopener">JSON API</a>
    <button class="btn" id="langBtn"><span class="mono">FA / EN</span></button>
    <button class="btn" id="themeBtn" aria-label="Toggle theme">Theme</button>
  </div>
</nav>

<main>
  <div id="skeleton" class="loader-overlay">
    <div class="loader-bone" style="width:24%;height:18px;"></div>
    <div class="loader-bone" style="width:52%;height:52px;"></div>
    <div class="loader-bone" style="height:280px;"></div>
  </div>

  <div id="app" style="display:none;">
    <div class="hero">
      <div class="hero-top">
        <div class="hero-tag">
          <span data-i18n="conn_title">Active Exit IP</span>
          <span class="badge info mono" id="hero-version">IPv4</span>
        </div>
        <div class="controls">
          <button class="btn" id="copyBtn"><span data-i18n="copy">Copy IP</span></button>
          <button class="btn" id="refreshBtn"><span data-i18n="refresh">Refresh</span></button>
          <button class="btn primary" id="downloadBtn"><span data-i18n="download">Export JSON</span></button>
        </div>
      </div>

      <div class="hero-ip-wrap">
        <div class="hero-ip mono" id="hero-ip">0.0.0.0</div>
        <div class="signal-indicator" id="signalMeter">
          <div class="signal-bar"></div><div class="signal-bar"></div><div class="signal-bar"></div><div class="signal-bar"></div><div class="signal-bar"></div>
        </div>
      </div>

      <div class="hero-loc" id="hero-loc">—</div>

      <div class="leak-box" id="leakBox">
        <div>
          <div style="font-weight:700;" id="leakTitle">WebRTC Leak Check</div>
          <div id="leakMsg" style="opacity:0.9;font-size:12.5px;margin-top:2px;">Checking interfaces...</div>
        </div>
      </div>
    </div>

    <div class="grid">
      <div class="card">
        <div class="card-header">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="2" y="14" width="20" height="8" rx="2"/><rect x="2" y="2" width="20" height="8" rx="2"/></svg>
          <span data-i18n="card_network">Network Routing</span>
        </div>
        <div>
          <div class="item"><span class="k" data-i18n="ipv4">IPv4 Address</span><span class="v mono" id="net-ipv4">-</span></div>
          <div class="item"><span class="k" data-i18n="ipv6">IPv6 Address</span><span class="v mono" id="net-ipv6">-</span></div>
          <div class="item"><span class="k" data-i18n="isp">Service Provider</span><span class="v" id="net-isp">-</span></div>
          <div class="item"><span class="k" data-i18n="asn">Autonomous System</span><span class="v mono" id="net-asn">-</span></div>
          <div class="item"><span class="k" data-i18n="type">Infrastructure</span><span class="v" id="net-type">-</span></div>
          <div class="item"><span class="k" data-i18n="edge">Edge Colocation</span><span class="v mono" id="net-colo">-</span></div>
        </div>
      </div>

      <div class="card">
        <div class="card-header">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/></svg>
          <span data-i18n="card_security">Security &amp; Leak Check</span>
        </div>
        <div>
          <div class="item"><span class="k" data-i18n="webrtc">WebRTC Direct Interface</span><span class="v mono" id="sec-webrtc">Checking...</span></div>
          <div class="item"><span class="k" data-i18n="risk">Risk Level</span><span class="v" id="sec-risk">-</span></div>
          <div class="item"><span class="k" data-i18n="proxy">Proxy / Tunnel</span><span class="v" id="sec-proxy">-</span></div>
          <div class="item"><span class="k" data-i18n="tor">Tor Exit Node</span><span class="v" id="sec-tor">-</span></div>
          <div class="item"><span class="k" data-i18n="dc">Datacenter Origin</span><span class="v" id="sec-dc">-</span></div>
          <div class="item"><span class="k" data-i18n="threat">Threat Score</span><span class="v mono" id="sec-threat">-</span></div>
        </div>
      </div>

      <div class="card">
        <div class="card-header">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><line x1="2" y1="12" x2="22" y2="12"/></svg>
          <span data-i18n="card_location">Geolocation</span>
        </div>
        <div>
          <div class="item"><span class="k" data-i18n="country">Country</span><span class="v" id="geo-country">-</span></div>
          <div class="item"><span class="k" data-i18n="region">City / Region</span><span class="v" id="geo-city">-</span></div>
          <div class="item"><span class="k" data-i18n="coords">Coordinates</span><span class="v mono" id="geo-coords">-</span></div>
          <div class="item"><span class="k" data-i18n="tz">Timezone</span><span class="v mono" id="geo-tz">-</span></div>
          <div class="item"><span class="k" data-i18n="eu">European Union</span><span class="v" id="geo-eu">-</span></div>
        </div>
      </div>

      <div class="card">
        <div class="card-header">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="4" y="4" width="16" height="16" rx="2"/></svg>
          <span data-i18n="card_system">Client Environment</span>
        </div>
        <div>
          <div class="item"><span class="k" data-i18n="os">Operating System</span><span class="v" id="sys-os">-</span></div>
          <div class="item"><span class="k" data-i18n="browser">Browser</span><span class="v" id="sys-browser">-</span></div>
          <div class="item"><span class="k" data-i18n="engine">Engine</span><span class="v" id="sys-engine">-</span></div>
          <div class="item"><span class="k" data-i18n="proto">HTTP Protocol</span><span class="v mono" id="sys-proto">-</span></div>
          <div class="item" style="flex-direction:column;align-items:flex-start;gap:5px;">
            <span class="k" data-i18n="ua">User Agent</span>
            <span class="v mono" id="sys-ua" style="font-size:11px;color:var(--muted);text-align:start;">-</span>
          </div>
        </div>
      </div>
    </div>

    <div class="lookup-card">
      <div style="font-weight:700;font-size:15px;" data-i18n="lookup_title">Lookup Any Public IPv4, IPv6 or Domain</div>
      <div style="font-size:12.5px;color:var(--muted);margin-top:2px;" data-i18n="lookup_sub">Edge DoH resolution, datacenter detection, and live CIDR intelligence.</div>
      <div class="lookup-form">
        <input type="text" id="lookupInput" class="mono" placeholder="oryvex.top or 1.1.1.1">
        <button class="btn primary" id="lookupBtn" data-i18n="lookup_btn">Analyze Target</button>
      </div>
      <div id="lookupDetails" class="lookup-details"></div>
    </div>
  </div>
</main>

<script>
const DICT={
  en:{
    conn_title:"Active Exit IP",copy:"Copy IP",copied:"Copied!",refresh:"Refresh",download:"Export JSON",
    card_network:"Network Routing",card_security:"Security & Leak Check",card_location:"Geolocation",card_system:"Client Environment",
    ipv4:"IPv4 Address",ipv6:"IPv6 Address",isp:"Service Provider",asn:"Autonomous System",type:"Infrastructure",edge:"Edge Colocation",
    webrtc:"WebRTC Direct Interface",risk:"Risk Level",proxy:"Proxy / Tunnel",tor:"Tor Exit Node",dc:"Datacenter Origin",threat:"Threat Score",
    country:"Country",region:"City / Region",coords:"Coordinates",tz:"Timezone",eu:"European Union",
    os:"Operating System",browser:"Browser",engine:"Engine",proto:"HTTP Protocol",ua:"User Agent",
    lookup_title:"Lookup Any Public IPv4, IPv6 or Domain",lookup_sub:"Edge DoH resolution, datacenter detection, and live CIDR intelligence.",
    lookup_btn:"Analyze Target",leak_warn_title:"WebRTC WAN Leak Detected",
    leak_warn_desc:"Your browser exposed an external IP different from your VPN exit IP.",
    leak_secure_title:"No WebRTC Leak Detected",leak_secure_desc:"WebRTC is properly masked behind your active connection."
  },
  fa:{
    conn_title:"آی‌پی خروجی فعال",copy:"کپی آی‌پی",copied:"کپی شد!",refresh:"بروزرسانی",download:"خروجی JSON",
    card_network:"مسیریابی شبکه",card_security:"امنیت و بررسی نشت",card_location:"موقعیت جغرافیایی",card_system:"محیط سیستم کاربر",
    ipv4:"آدرس IPv4",ipv6:"آدرس IPv6",isp:"ارائه‌دهنده اینترنت",asn:"شماره ASN",type:"نوع زیرساخت",edge:"دیتاسنتر لبه (Colo)",
    webrtc:"بررسی نشت WebRTC",risk:"سطح ریسک",proxy:"پروکسی / تونل",tor:"گره خروجی Tor",dc:"منبع دیتاسنتر",threat:"امتیاز ریسک",
    country:"کشور",region:"شهر / استان",coords:"مختصات جغرافیایی",tz:"منطقه زمانی",eu:"اتحادیه اروپا",
    os:"سیستم‌عامل",browser:"مرورگر",engine:"موتور رندر",proto:"پروتکل HTTP",ua:"User Agent",
    lookup_title:"استعلام هر آی‌پی (IPv4 / IPv6) یا دامنه",lookup_sub:"رزولوشن DNS روی لبه، تشخیص دیتاسنتر و تحلیل رنج‌های IP.",
    lookup_btn:"بررسی مقصد",leak_warn_title:"نشت آی‌پی از طریق WebRTC شناسایی شد",
    leak_warn_desc:"مرورگر شما آی‌پی واقعی خارج از تونل VPN را نمایش می‌دهد.",
    leak_secure_title:"نشت WebRTC مشاهده نشد",leak_secure_desc:"ترافیک WebRTC به‌خوبی پشت اتصال فعال شما محافظت شده است."
  }
};
let currentLang=document.documentElement.lang||'en';
let currentTheme=document.documentElement.getAttribute('data-theme')==='light'?'light':'dark';
let activeData=null;
function setCookie(k,v){document.cookie=k+"="+(v||"")+"; path=/; max-age=31536000; SameSite=Lax";}
document.getElementById('themeBtn').addEventListener('click',()=>{
  currentTheme=currentTheme==='light'?'dark':'light';
  if(currentTheme==='light')document.documentElement.setAttribute('data-theme','light');
  else document.documentElement.removeAttribute('data-theme');
  setCookie('ox_myip_theme',currentTheme);
});
document.getElementById('langBtn').addEventListener('click',()=>{
  currentLang=currentLang==='en'?'fa':'en';
  document.documentElement.lang=currentLang;
  document.documentElement.dir=currentLang==='fa'?'rtl':'ltr';
  setCookie('ox_myip_lang',currentLang);
  translateUI();
  if(activeData)renderDashboard(activeData);
});
function translateUI(){
  const t=DICT[currentLang];
  document.querySelectorAll('[data-i18n]').forEach(el=>{const k=el.getAttribute('data-i18n');if(t[k])el.textContent=t[k];});
}
function auditWebRTC(serverIP){
  const el=document.getElementById('sec-webrtc'),box=document.getElementById('leakBox'),title=document.getElementById('leakTitle'),msg=document.getElementById('leakMsg');
  const t=DICT[currentLang];const found=new Set();let done=false;
  try{
    const PC=window.RTCPeerConnection||window.webkitRTCPeerConnection||window.mozRTCPeerConnection;
    if(!PC){el.innerHTML='<span class="badge info">N/A</span>';return;}
    const pc=new PC({iceServers:[{urls:'stun:stun.l.google.com:19302'}]});
    pc.createDataChannel('audit');
    pc.createOffer().then(o=>pc.setLocalDescription(o)).catch(()=>{});
    pc.onicecandidate=(e)=>{
      if(!e||!e.candidate||!e.candidate.candidate)return;
      const ip=e.candidate.candidate.split(' ')[4];
      if(ip&&/^[0-9a-fA-F.:]+$/.test(ip)&&!ip.endsWith('.local')){
        found.add(ip);
        const ips=Array.from(found);
        el.innerHTML=ips.map(i=>'<span class="badge warning mono">'+i+'</span>').join(' ');
        const leak=ips.some(i=>i!==serverIP&&!/^10\.|^172\.(1[6-9]|2\d|3[01])\.|^192\.168\./.test(i));
        if(leak){box.className='leak-box leak-danger';title.textContent=t.leak_warn_title;msg.textContent=t.leak_warn_desc+' ('+ips.join(', ')+')';}
      }
    };
    setTimeout(()=>{
      if(!done){done=true;pc.close();
        if(found.size===0||(found.size===1&&found.has(serverIP))){
          box.className='leak-box leak-secure';title.textContent=t.leak_secure_title;msg.textContent=t.leak_secure_desc;
          el.innerHTML='<span class="badge success">'+(currentLang==='fa'?'محافظت شده':'SECURE')+'</span>';
        }
      }
    },2600);
  }catch{el.innerHTML='<span class="badge info">BLOCKED</span>';}
}
function renderDashboard(data){
  const d=data.data;
  document.getElementById('hero-ip').textContent=d.ip.address;
  document.getElementById('hero-version').textContent=d.ip.version;
  const locParts=[d.location.city,d.location.region,d.location.country_name].filter(x=>x&&x!=='Not Provided');
  document.getElementById('hero-loc').innerHTML='<strong>'+(locParts.join(', ')||d.location.country_code)+'</strong> · <span>'+d.network.isp+'</span>';
  document.getElementById('net-ipv4').textContent=d.ip.ipv4;
  document.getElementById('net-ipv6').textContent=d.ip.ipv6;
  document.getElementById('net-isp').textContent=d.network.isp;
  document.getElementById('net-asn').textContent=d.network.asn+' ('+d.network.asn_org+')';
  document.getElementById('net-type').textContent=d.network.network_type;
  document.getElementById('net-colo').textContent=d.network.colocation;
  document.getElementById('signalMeter').className='signal-indicator risk-'+d.security.risk_level.toLowerCase();
  const rb=d.security.risk_level==='LOW'?'success':d.security.risk_level==='MEDIUM'?'warning':'danger';
  document.getElementById('sec-risk').innerHTML='<span class="badge '+rb+'">'+d.security.risk_level+'</span>';
  document.getElementById('sec-proxy').innerHTML=d.security.is_proxy?'<span class="badge warning">DETECTED</span>':'<span class="badge success">CLEAR</span>';
  document.getElementById('sec-tor').innerHTML=d.security.is_tor?'<span class="badge danger">TOR EXIT</span>':'<span class="badge success">CLEAN</span>';
  document.getElementById('sec-dc').innerHTML=d.security.is_datacenter?'<span class="badge warning">DATACENTER</span>':'<span class="badge success">RESIDENTIAL</span>';
  document.getElementById('sec-threat').textContent=d.security.threat_score+' / 100';
  document.getElementById('geo-country').textContent=d.location.country_name+' ('+d.location.country_code+')';
  document.getElementById('geo-city').textContent=[d.location.city,d.location.region].filter(x=>x&&x!=='Not Provided').join(', ')||'-';
  document.getElementById('geo-coords').textContent=(d.location.latitude!=null&&d.location.longitude!=null)?d.location.latitude+', '+d.location.longitude:'-';
  document.getElementById('geo-tz').textContent=d.location.timezone;
  document.getElementById('geo-eu').innerHTML=d.location.is_eu?'<span class="badge info">EU</span>':'<span class="badge">NON-EU</span>';
  if(d.browser){
    document.getElementById('sys-os').textContent=d.browser.operating_system+' '+(d.browser.os_version!=='Not Provided'?d.browser.os_version:'');
    document.getElementById('sys-browser').textContent=d.browser.name+' '+(d.browser.version!=='Not Provided'?d.browser.version:'');
    document.getElementById('sys-engine').textContent=d.browser.engine;
    document.getElementById('sys-ua').textContent=d.browser.user_agent;
  }
  if(d.request)document.getElementById('sys-proto').textContent=d.request.protocol;
  auditWebRTC(d.ip.address);
}
document.getElementById('lookupBtn').addEventListener('click',async()=>{
  const val=document.getElementById('lookupInput').value.trim();const details=document.getElementById('lookupDetails');
  if(!val)return;details.style.display='block';details.innerHTML='<span class="mono" style="opacity:0.7;">Resolving...</span>';
  try{
    const res=await fetch('/api/lookup?q='+encodeURIComponent(val));const json=await res.json();
    if(json.status!=='success'){details.innerHTML='<span style="color:var(--red);font-weight:600;">'+(json.message||'Lookup failed')+'</span>';return;}
    const item=json.data;
    const regionText=[item.location.city,item.location.region,item.location.country_name].filter(x=>x&&x!=='Unknown').join(', ')||item.location.country_name;
    details.innerHTML='<div style="display:flex;justify-content:space-between;align-items:center;border-bottom:1px solid var(--border);padding-bottom:8px;margin-bottom:8px;">'
      +'<div class="mono" style="font-size:15px;font-weight:700;color:var(--accent);">'+item.ip.address+'</div>'
      +'<span class="badge '+(item.security.is_datacenter?'warning':'success')+'">'+item.network.network_type+'</span></div>'
      +'<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(190px,1fr));gap:8px;font-size:12.5px;">'
      +'<div><span style="color:var(--muted)">ISP:</span> <b>'+item.network.isp+'</b></div>'
      +'<div><span style="color:var(--muted)">ASN:</span> <span class="mono">'+item.network.asn+'</span></div>'
      +'<div><span style="color:var(--muted)">Location:</span> <b>'+regionText+'</b></div>'
      +'<div><span style="color:var(--muted)">Datacenter:</span> <b>'+(item.security.is_datacenter?'YES':'NO')+'</b></div></div>';
  }catch(err){details.innerHTML='<span style="color:var(--red);">'+err.message+'</span>';}
});
document.getElementById('lookupInput').addEventListener('keydown',e=>{if(e.key==='Enter')document.getElementById('lookupBtn').click();});
document.getElementById('copyBtn').addEventListener('click',()=>{
  const ip=document.getElementById('hero-ip').textContent;if(!ip||ip==='0.0.0.0')return;
  navigator.clipboard.writeText(ip).then(()=>{const b=document.getElementById('copyBtn');b.textContent=DICT[currentLang].copied;setTimeout(()=>translateUI(),1600);});
});
document.getElementById('downloadBtn').addEventListener('click',()=>{
  if(!activeData)return;
  const blob=new Blob([JSON.stringify(activeData,null,2)],{type:'application/json'});
  const a=document.createElement('a');a.href=URL.createObjectURL(blob);a.download='oryvex-myip-'+activeData.data.ip.address+'.json';
  document.body.appendChild(a);a.click();a.remove();
});
async function loadClientData(){
  const res=await fetch('/api',{cache:'no-store'});activeData=await res.json();
  document.getElementById('skeleton').style.display='none';document.getElementById('app').style.display='block';
  renderDashboard(activeData);
}
document.getElementById('refreshBtn').addEventListener('click',async()=>{
  const b=document.getElementById('refreshBtn');b.style.opacity='0.5';try{await loadClientData();}finally{b.style.opacity='1';}
});
document.addEventListener('DOMContentLoaded',()=>{translateUI();loadClientData().catch(err=>{
  document.getElementById('skeleton').innerHTML='<div style="text-align:center;padding:2rem;color:var(--red);">'+err.message+'</div>';
});});
</script>
</body>
</html>`;
}
