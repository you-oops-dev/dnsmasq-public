#!/usr/bin/env bash

auto_reboot_service_after_upd_list=n

if [ "$UID" -ne "0" ]; then
    echo -e "\n\e[0;33m[${0##*/}]\e[1;31m Error: \e[0;33mYOU MUST BE ROOT TO USE THIS!"
    echo -e "\e[0;35mTip: \e[0;33mPrecede your command with 'sudo'\e[0m\n"
    exit 1
fi
USERNAME=root
export HOME_GITHUB=$(pwd)
export LANG=en_US.UTF-8
export CHARSET=UTF-8

# Сетевые запросы: ограничиваем время ожидания и число повторов,
# чтобы один недоступный источник не подвешивал весь job.
FETCH_CONNECT_TIMEOUT="${FETCH_CONNECT_TIMEOUT:-10}"
FETCH_MAX_TIME="${FETCH_MAX_TIME:-180}"
FETCH_RETRIES="${FETCH_RETRIES:-3}"

fetch() {
    local rc=0 url
    for url in "$@"; do
        if ! curl -fsSL -4 \
            --connect-timeout "$FETCH_CONNECT_TIMEOUT" \
            --max-time "$FETCH_MAX_TIME" \
            --retry "$FETCH_RETRIES" \
            --retry-delay 2 \
            --retry-connrefused \
            --speed-limit 1024 --speed-time 30 \
            "$url"; then
            echo "[fetch] ОШИБКА загрузки: $url" >&2
            rc=1
        fi
    done
    return "$rc"
}

fetch_to_file() {
    local dest="$1"; shift
    local tmp
    tmp="$(mktemp "${dest}.XXXXXX")" || return 1
    if fetch "$@" > "$tmp" && [[ -s "$tmp" ]]; then
        mv -f "$tmp" "$dest"
    else
        [[ -s "$tmp" ]] || echo "[fetch] ОШИБКА: пустой ответ для $*" >&2
        rm -f "$tmp"
        : > "$dest"
        return 1
    fi
}

fetch_to_dir() {
    local dir="$1"; shift
    local url name
    for url in "$@"; do
        if [[ "$url" == */ ]]; then
            name="index.html"
        else
            name="${url%%[?#]*}"
            name="${name##*/}"
            [[ -n "$name" ]] || name="index.html"
        fi
        fetch_to_file "${dir%/}/$name" "$url" || true
    done
}

# Сортировка с байтовым сравнением (C locale) и временными файлами в /tmp (tmpfs)
csort() {
    LC_ALL=C sort -T /tmp "$@"
}


delele_dir(){
    rm -rf /tmp/filter/
}

if [[ -d /tmp/filter ]]; then
    echo "Очистка существующих листов..."
    delele_dir
fi

if [[ -f /tmp/01_unbound_filters.hostname ]]; then
    rm /tmp/01_unbound_filters.hostname
fi

if [[ -f /etc/unbound/unbound.conf.d/01_unbound_filters.conf ]]; then
    rm /etc/unbound/unbound.conf.d/01_unbound_filters.conf
fi

echo ""

mkdir -pv /tmp/filter/
echo "Загрузка листа... Содержит домена трекеров"
fetch_to_file /tmp/filter/Airelle-trc.hostname https://v.firebog.net/hosts/Airelle-trc.txt
echo ""

echo "YouTube ads block..."
fetch https://raw.githubusercontent.com/deathbybandaid/piholeparser/master/Subscribable-Lists/ParsedBlacklists/Adblock-YouTube-Ads.txt | awk -F\# '$1!="" { print $1 ;}' | sed '/#/d' | csort -u > /tmp/filter/youtube_ads.hostname

echo "Загрузка листа... Содержит домена трекеров"
fetch_to_dir /tmp/filter/ https://raw.githubusercontent.com/crazy-max/WindowsSpyBlocker/master/data/hosts/spy.txt
sed -i '/vortex.data.microsoft.com/d; /vortex-win.data.microsoft.com/d' /tmp/filter/spy.txt
cat /tmp/filter/spy.txt | awk -F\# '$1!="" { print $1 ;}' | awk '{print $2}' > /tmp/filter/spy.hostname
echo ""

fetch_to_dir /tmp/filter/ https://bitbucket.org/ethanr/dns-blacklists/raw/8575c9f96e5b4a1308f2f12394abd86d0927a4a0/bad_lists/Mandiant_APT1_Report_Appendix_D.txt
cat /tmp/filter/Mandiant_APT1_Report_Appendix_D.txt | sed '/#/d' | csort -u > /tmp/filter/Mandiant_APT1_Report_Appendix_D.hostname
rm -fv /tmp/filter/Mandiant_APT1_Report_Appendix_D.txt

fetch https://raw.githubusercontent.com/FadeMind/hosts.extras/master/add.Risk/hosts | sed -e 's/0.0.0.0 //g' -e '/#/d' | csort -u > /tmp/filter/add_Risk.hostname

fetch https://raw.githubusercontent.com/DRSDavidSoft/additional-hosts/master/domains/blacklist/fake-domains.txt | sed -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/ //g' -e '/#/d' | csort -u > /tmp/filter/fake-domains.hostname

fetch https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/gambling-social/hosts | sed -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e '/:/d' -e '/ip6/d' -e '/!/d' -e '/#/d' -e 's/ //g' | csort -u > /tmp/filter/gambling-social.hostname

fetch https://adblock.mahakala.is/ | sed -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e '/:/d' -e '/ip6/d' -e '/!/d' -e '/#/d' -e 's/ //g' | csort -u > /tmp/filter/mahakala.hostname

#wget -4q -nv -O - https://block.energized.pro/blu/formats/domains.txt | sed 's/0.0.0.0 //g' | sed 's/127.0.0.1 //g' | sed '/:/d' | sed '/ip6/d' | sed '/!/d' | sed '/#/d' | sed 's/ //g' | sort -T /root/ | uniq > /tmp/filter/energized.hostname

fetch https://raw.githubusercontent.com/DataMaster-2501/DataMaster-Android-AdBlock-Hosts/master/hosts | sed -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e '/:/d' -e '/ip6/d' -e '/!/d' -e '/#/d' -e 's/ //g' | csort -u > /tmp/filter/DataMaster.hostname

fetch https://raw.githubusercontent.com/blocklistproject/Lists/master/scam.txt | sed -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/ //g' -e '/#/d' | csort -u > /tmp/filter/scam.hostname

echo "Загрузка список хостов TikTok (но не включаем его)"
fetch_to_dir /tmp/filter/ https://raw.githubusercontent.com/d43m0nhLInt3r/socialblocklists/master/TikTok/tiktokblocklistWithoutRegex.txt
cat /tmp/filter/tiktokblocklistWithoutRegex.txt | awk '{print $2}' > /tmp/filter/tiktok_block.hostname_off
echo ""

echo "Загрузка листа... Содержит домена вредоностных сайтов с вредоностным ПО..."
fetch_to_dir /tmp/filter/ https://urlhaus.abuse.ch/downloads/hostfile/
#Конвертирование DOS>UTF-8
tr -d '\r' < /tmp/filter/index.html > /tmp/filter/index.utf8
rm /tmp/filter/index.html
cat /tmp/filter/index.utf8 | awk -F\# '$1!="" { print $1 ;}' | grep -i 127.0.0.1 | awk '{print $2}' > /tmp/filter/index.hostname
rm /tmp/filter/index.utf8
echo ""

#echo "Загрузка листа... Содержит домена вредоностных сайтов с вредоностным ПО..." #Майнинг браузерный (нужно парсить было без стало с ним)
#wget -4 -nv -O /tmp/filter/list.hostname_off https://gitlab.com/ZeroDot1/CoinBlockerLists/raw/master/list.txt
#echo ""

echo "Загрузка листа... Содержит домена для блокировки рекламы.Оч.Жесткая блокировка"
fetch_to_dir /tmp/filter/ https://raw.githubusercontent.com/jerryn70/GoodbyeAds/master/Hosts/GoodbyeAds-Ultra.txt
#Чистка
cat /tmp/filter/GoodbyeAds-Ultra.txt | awk -F\# '$1!="" { print $1 ;}' | grep -i 0.0.0.0 | sed '/0.0.0.0 0.0.0.0/d' | awk '{print $2}' > /tmp/filter/GoodbyeAds-Ultra.hostname
echo ""

echo "Загрузка листа... Содержит домена для блокировки Facebook..."
fetch_to_dir /tmp/filter/ https://github.com/d43m0nhLInt3r/socialblocklists/raw/master/Facebook/facebookblocklist.txt
#Чистка от закоментированых строк
cat /tmp/filter/facebookblocklist.txt | awk '{print $2}' > /tmp/filter/facebookblocklist.hostname.hostname_off
echo ""

echo "Загрузка листа... Содержит домена для блокировки Майнеров..."
fetch_to_file /tmp/filter/adblock-nocoin.txt https://raw.githubusercontent.com/hoshsadiq/adblock-nocoin-list/master/hosts.txt
#Чистка от закоментированых строк
cat /tmp/filter/adblock-nocoin.txt | awk -F\# '$1!="" { print $1 ;}' | awk '{print $2}' > /tmp/filter/adblock-nocoin.hostname
echo ""

echo "Загрузка листа... Многоцелевой"
fetch_to_file /tmp/filter/serverlist.php https://pgl.yoyo.org/adservers/serverlist.php
#Чистка от HTML-кода
cat /tmp/filter/serverlist.php | sed 's/<\/*[^>]*>//g' | grep ^127.0.0.1 | awk '{print $2}' > /tmp/filter/serverlist.hostname
echo ""

echo "Загрузка листа для блокировки рекламы..."
fetch_to_file /tmp/filter/01_hosts.txt https://raw.githubusercontent.com/Yhonay/antipopads/master/hosts
cat /tmp/filter/01_hosts.txt | awk -F\# '$1!="" { print $1 ;}' | awk '{print $2}' > /tmp/filter/antipopads.hostname
echo ""

##Блокирует платные подписки от ОПСОС
echo "Загрузка листа... Содержит домена для блокировки wap-click..."
#BEELINE
fetch_to_file /tmp/filter/wapclick_beeline.txt https://raw.githubusercontent.com/mtxadmin/ublock/master/hosts/subdomains/_wapclick_beeline_podpiski_all
#MEGAFON
fetch_to_file /tmp/filter/wapclick_megafon.txt https://raw.githubusercontent.com/mtxadmin/ublock/master/hosts/subdomains/_wapclick_megafon_all
#MEGAFON 2
fetch_to_file /tmp/filter/wapclick_megafon2.txt https://raw.githubusercontent.com/mtxadmin/ublock/master/hosts/subdomains/_wapclick_megafon_podpiski_all
#MTS
fetch_to_file /tmp/filter/wapclick_mts.txt https://raw.githubusercontent.com/mtxadmin/ublock/master/hosts/subdomains/_wapclick_mts_podpiski_all
#ALL
fetch_to_file /tmp/filter/wapclick_all.txt https://raw.githubusercontent.com/mtxadmin/ublock/master/hosts/subdomains/_wapclick_all
cat /tmp/filter/wapclick_*.txt | awk -F\! '$1!="" { print $1 ;}' | csort -u | sed '1d'  > /tmp/filter/01_anti_wapclick.hostname
#echo ""

#Блокировка онлайн-казино
echo "Загрузка листа... Содержит домена онлайн-казино..."
#Azino
fetch_to_file /tmp/filter/01_azino.txt https://raw.githubusercontent.com/mtxadmin/ublock/master/hosts/subdomains/_all_bets_are_off__azino7_all
#1xbet
fetch_to_file /tmp/filter/01_1xbet.txt https://raw.githubusercontent.com/mtxadmin/ublock/master/hosts/subdomains/_all_bets_are_off__1xbet_all
cat /tmp/filter/01_{azino,1xbet}.txt | awk -F\! '$1!="" { print $1 ;}' | csort -u | sed '1d' > /tmp/filter/01_casino.hostname
echo ""
echo "Блокировка рекламы"
fetch_to_file /tmp/filter/RUAdListBitBlock.hostname https://raw.githubusercontent.com/deathbybandaid/piholeparser/master/Subscribable-Lists/ParsedBlacklists/RUAdListBitBlock.txt
fetch_to_file /tmp/filter/RUAdListBitBlock1.hostname https://raw.githubusercontent.com/deathbybandaid/piholeparser/master/Subscribable-Lists/ParsedBlacklists/RUAdListCounters.txt
fetch_to_file /tmp/filter/RUAdListBitBlock2.hostname https://raw.githubusercontent.com/deathbybandaid/piholeparser/master/Subscribable-Lists/ParsedBlacklists/RU-AdList.txt
fetch_to_file /tmp/filter/RUAdListBitBlock3.hostname https://raw.githubusercontent.com/deathbybandaid/piholeparser/master/Subscribable-Lists/CountryCodesLists/Russia.txt
fetch_to_file /tmp/filter/RUAdListBitBlock4.txt https://raw.githubusercontent.com/parseword/nolovia/master/skel/hosts-government-malware.txt
cat /tmp/filter/RUAdListBitBlock4.txt | sed -e '/#/d' -e '/!/d' | csort -u > /tmp/filter/RUAdListBitBlock4.hostname
#wget -4 -nv -O /tmp/filter/RUAdListBitBlock5.txt https://block.energized.pro/blu/formats/domains.txt
#cat /tmp/filter/RUAdListBitBlock5.txt | sed '/#/d' | sed '/!/d' | sort -T /root/ | uniq > /tmp/filter/RUAdListBitBlock5.hostname
fetch_to_file /tmp/filter/RUAdListBitBlock6.txt https://schakal.ru/hosts/alive_hosts.txt
cat /tmp/filter/RUAdListBitBlock6.txt | sed '/#/d' | awk -F\# '$1!="" { print $1 ;}' | grep -i 0.0.0.0 | sed -e '/0.0.0.0 0.0.0.0/d' -e 's/^0.0.0.0 //g' | csort -u > /tmp/filter/RUAdListBitBlock6.hostname
fetch_to_file /tmp/filter/RUAdListBitBlock7.txt https://raw.githubusercontent.com/r-a-y/mobile-hosts/master/AdguardDNS.txt
cat /tmp/filter/RUAdListBitBlock7.txt | sed '/#/d' | awk -F\# '$1!="" { print $1 ;}' | grep -i 0.0.0.0 | sed -e '/0.0.0.0 0.0.0.0/d' -e 's/^0.0.0.0 //g' | csort -u > /tmp/filter/RUAdListBitBlock7.hostname
fetch https://raw.githubusercontent.com/AdguardTeam/AdGuardSDNSFilter/refs/heads/master/Filters/rules.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e '/\//d' -e '/\*/d' -e 's/\^//g' | sed 's/||//g' >> /tmp/filter/RUAdListBitBlock7.hostname
csort -u /tmp/filter/RUAdListBitBlock7.hostname | sed -e 's/ /\n/g' -e 's/ //g' | sed -r '/^\s*$/d' | sed -e 's/[<>]//g' -e 's/^https\?:\/\///g' | sponge /tmp/filter/RUAdListBitBlock7.hostname
fetch https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/refs/heads/master/rule/AdGuard/AdvertisingLite/AdvertisingLite.txt | sed -e '/#/d' -e 's/!//g' -e 's/||//g' -e 's/\^//g' -e '/[А-Я]/d' -e '/[а-я]/d' | csort -u > /tmp/filter/AdvertisingLite.hostname
fetch https://gitlab.com/kowith337/PersonalFilterListCollection/raw/master/hosts/hosts_google_adservice_id.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/0.0.0.0 //g' | sed 's/127.0.0.1 //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://dl.comss.org/download/Comss-filters.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
#4PDA Community hosts blacklist
fetch https://schakal.ru/hosts/hosts.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://schakal.ru/hosts/alive_hosts_ru_com.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://schakal.ru/hosts/alive_hosts_ru_com_zen.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/deathbybandaid/piholeparser/master/Subscribable-Lists/ParsedBlacklists/ABP-X-Files.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/deathbybandaid/piholeparser/master/Subscribable-Lists/ParsedBlacklists/RUAdListCounters.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/allendema/noplaylist/main/NoPlayList.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/austinheap/sophos-xg-block-lists/master/mvps-hosts-file.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/angelics/pfbng/master/ads/ads-domain-list.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/austinheap/sophos-xg-block-lists/master/spotifyads.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/deathbybandaid/piholeparser/master/Subscribable-Lists/ParsedBlacklists/uAssetsFilters.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/Perflyst/PiHoleBlocklist/master/SmartTV-AGH.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/|//g' -e 's/@//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e '/*/d' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/Perflyst/PiHoleBlocklist/refs/heads/master/android-tracking.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e 's/\^//g' -e 's/||//g' -e 's/|//g' -e 's/@//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e '/*/d' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' | csort -u | sed 's/\t//g' | sed 's/ //g' >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e '/ip6-/d' -e '/255.255.255.255/d' -e '/.localdomain/d' -e '/fe80/d' -e '/local/d' -e 's/\^//g' -e 's/||//g' -e 's/|//g' -e 's/@//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e '/*/d' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' -e 's/\t//g' -e 's/ //g' | csort -u >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/AdguardTeam/FiltersRegistry/master/filters/filter_15_DnsFilter/filter.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e '/ip6-/d' -e '/255.255.255.255/d' -e '/.localdomain/d' -e '/fe80/d' -e '/local/d' -e 's/\^//g' -e 's/||//g' -e 's/|//g' -e 's/@//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e '/*/d' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' -e 's/\t//g' -e 's/ //g' | csort -u >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/pro-onlydomains.txt | sed -e '/#/d' -e '/!/d' -e '/!!/d' -e '/ip6-/d' -e '/255.255.255.255/d' -e '/.localdomain/d' -e '/fe80/d' -e '/local/d' -e 's/\^//g' -e 's/||//g' -e 's/|//g' -e 's/@//g' -e 's/127.0.0.1 localhost//g' -e 's/::1 localhost//g' -e 's/0.0.0.0 //g' -e 's/127.0.0.1 //g' -e '/*/d' -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' -e 's/\t//g' -e 's/ //g' | csort -u >> /tmp/filter/AdvertisingLite.hostname
fetch https://www.cromite.org/filters/badmojr-1Hosts-master-Pro-adblock.txt | sed -e '/!/d' -e 's/||//g' -e 's/\^//g' -e '/#/d' | csort -u >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/deathbybandaid/piholeparser/master/Subscribable-Lists/ParsedBlacklists/Adblock-YouTube-Ads.txt | sed -e '/!/d' -e '/#/d' | csort -u >> /tmp/filter/AdvertisingLite.hostname
fetch https://winhelp2002.mvps.org/hosts.txt | sed -e '/!/d' -e '/#/d' -e '/127.0.0.1/d' | sed -r '/^\s*$/d' | awk '{print $2}' | csort -u >> /tmp/filter/AdvertisingLite.hostname
fetch https://adaway.org/hosts.txt | sed -e '/!/d' -e '/#/d' | sed -r '/^\s*$/d' | awk '{print $2}' | csort -u >> /tmp/filter/AdvertisingLite.hostname
fetch https://hostsfile.mine.nu/Hosts | sed -e '/!/d' -e '/#/d' -e '/127.0.0.1     localhost/d' | sed -r '/^\s*$/d' | awk '{print $2}' | csort -u >> /tmp/filter/AdvertisingLite.hostname
fetch https://raw.githubusercontent.com/Kittyskj/FreeFromMi/refs/heads/main/hosts | sed -e '/!/d' -e '/#/d' -e '/^127.0.0.1/d' -e '/^255.255.255.255/d' -e '/^\:\:1/d' -e '/^fe80\:\:1\%lo0/d' -e '/^ff00::0/d' -e '/^ff02::1/d' -e '/^ff02::2/d' -e '/^ff02::3/d' -e '/0.0.0.0 0.0.0.0/d' | sed -r '/^\s*$/d' | awk '{print $2}' | csort -u >> /tmp/filter/AdvertisingLite.hostname
echo ""

echo "Объеденение несколько списков в один список..."
cat /tmp/filter/*.hostname > /tmp/filter/unbound.hostname
echo ""

echo -e "\e[1;33mПовторно чистим на всякий пожарный случай...\033[0m"
# Чистим списки одним проходом sed вместо десятков перезаписей файла
sed -i \
    -e 's/^0.0.0.0//g' \
    -e 's/^127.0.0.1//g' \
    -e '/#/d' \
    -e 's/<\/*[^>]*>//g' \
    -e 's/\t//g' \
    -e '/\$/d' \
    -e '/^!/d' \
    -e '/^!!/d' \
    -e '/[А-Я]/d' \
    -e '/[а-я]/d' \
    -e 's/^ *//g' \
    -e 's/ //g' \
    /tmp/filter/unbound.hostname
csort -u /tmp/filter/unbound.hostname | sed '1d' | sponge /tmp/filter/unbound.hostname
#######
##Блокировка
echo "iplogger.org
2no.co
iplogger.com
iplogger.ru
yip.su
iplogger.co
iplogger.info
ipgrabber.ru
ipgraber.ru
iplis.ru
02ip.ru
gatpsstat.com
fri-gate.org
frigateblocklist.com
fr11.friproxy.biz
uk11.friproxy.biz
apigo.fri-gate
ip.fri-gate.org
support.fri-gate.org
gatpsstat.com
www.expressvpn.com
expressvpn.com" >> /tmp/filter/unbound.hostname
##Реклама в приложениях
echo "pagead2.googlesyndication.com
mobile.yandexadexchange.net
googleads.g.doubleclick.net
firestore.googleapis.com" >> /tmp/filter/unbound.hostname
#Реклама от Яндекс
echo "report.appmetrica.yandex.net" >> /tmp/filter/unbound.hostname
#Реклама от Гугл
echo "userlocation.googleapis.com
ads.google.com
safebrowsing.googleapis.com" >> /tmp/filter/unbound.hostname
#Вариант рекламных хостов от d3ward.github.io
echo "pagead2.googlesyndication.com
adservice.google.com
pagead2.googleadservices.com
googleadservices.com
static.media.net
media.net
adservetx.media.net
doubleclick.net
ad.doubleclick.net
static.doubleclick.net
m.doubleclick.net
fastclick.com
fastclick.net
media.fastclick.net
cdn.fastclick.net
amazonaax.com
amazonclix.com
assoc-amazon.com
google-analytics.com
ssl.google-analytics.com
hotjar.com
static.hotjar.com
api-hotjar.com
hotjar-analytics.com
mouseflow.com
a.mouseflow.com
freshmarketer.com
luckyorange.com
cdn.luckyorange.com
w1.luckyorange.com
stats.wp.com
pixel.facebook.com
ads.facebook.com
an.facebook.com
static.ads-twitter.com
ads-api.twitter.com
ads.youtube.com
ads.yahoo.com
global.adserver.yahoo.com
analytics.yahoo.com
ads.yap.yahoo.com
appmetrica.yandex.com
yandexadexchange.net
analytics.mobile.yandex.net
adsdk.yandex.ru
an.yandex.ru
sba.yandex.net
report.appmetrica.yandex.net
favicon.yandex.net
samsungads.com
nmetrics.samsung.com
config.samsungads.com" >> /tmp/filter/unbound.hostname
echo "iplogger.org
2no.co
iplogger.com
iplogger.ru
yip.su
iplogger.co
iplogger.info
ipgrabber.ru
ipgraber.ru
iplis.ru
02ip.ru" >> /tmp/filter/unbound.hostname
echo "gatpsstat.com" >> /tmp/filter/unbound.hostname
#Fri-gate
echo "fri-gate.org" >> /tmp/filter/unbound.hostname
echo "frigateblocklist.com" >> /tmp/filter/unbound.hostname
echo "fr11.friproxy.biz" >> /tmp/filter/unbound.hostname
echo "uk11.friproxy.biz" >> /tmp/filter/unbound.hostname
echo "apigo.fri-gate" >> /tmp/filter/unbound.hostname
echo "ip.fri-gate.org" >> /tmp/filter/unbound.hostname
echo "support.fri-gate.org" >> /tmp/filter/unbound.hostname
echo "api3.fri-gate.eu" >> /tmp/filter/unbound.hostname
echo "api3.fri-gate0.eu" >> /tmp/filter/unbound.hostname
echo "api3.friproxy.biz" >> /tmp/filter/unbound.hostname
echo "api3.fri-gate.biz" >> /tmp/filter/unbound.hostname
echo "api3.friproxy0.org" >> /tmp/filter/unbound.hostname
echo "api3.friproxy.org" >> /tmp/filter/unbound.hostname
echo "s1814.frigateblocklist.com" >> /tmp/filter/unbound.hostname
echo "s814.frigateblocklist.com" >> /tmp/filter/unbound.hostname
echo "api.raygun.com" >> /tmp/filter/unbound.hostname
#######
csort -u /tmp/filter/unbound.hostname | sponge /tmp/filter/unbound.hostname

echo "Загрузка белого листа"
fetch_to_file /tmp/filter/whitelist.hostname https://raw.githubusercontent.com/anudeepND/whitelist/master/domains/whitelist.txt
fetch https://raw.githubusercontent.com/AdguardTeam/HttpsExclusions/master/exclusions/firefox.txt https://raw.githubusercontent.com/AdguardTeam/HttpsExclusions/master/exclusions/banks.txt https://raw.githubusercontent.com/AdguardTeam/HttpsExclusions/master/exclusions/android.txt https://raw.githubusercontent.com/AdguardTeam/HttpsExclusions/master/exclusions/issues.txt https://raw.githubusercontent.com/AdguardTeam/HttpsExclusions/master/exclusions/mac.txt https://raw.githubusercontent.com/AdguardTeam/HttpsExclusions/master/exclusions/sensitive.txt https://raw.githubusercontent.com/AdguardTeam/HttpsExclusions/master/exclusions/windows.txt https://raw.githubusercontent.com/privacy-protection-tools/dead-horse/master/anti-ad-white-list.txt | sed -e '/\/\//d' -e '/#/d' -e '/\$/d' -e 's/<\/*[^>]*>//g' | csort -u >> /tmp/filter/whitelist.hostname
fetch https://raw.githubusercontent.com/Ultimate-Hosts-Blacklist/whitelist/master/domains.list | sed -e '/REG/d' -e '/[0-9].[0-9].[0-9].[0-9]/d' -e 's/ALL .//g' -e '/ALL/d' -e '/RZD/d' -e '/[А-Я]/d' | sed '/[а-я]/d' >> /tmp/filter/whitelist.hostname
fetch https://raw.githubusercontent.com/EnergizedProtection/unblock/master/basic/formats/dnsmasq.conf | grep -i server= | awk -F / '{print $2}' >> /tmp/filter/whitelist.hostname
echo ""
cat /tmp/secret-list/whitelist.hostname >> /tmp/filter/whitelist.hostname
rm -fvr /tmp/secret-list/
csort -u /tmp/filter/whitelist.hostname | sed -e 's/ /\n/g' -e 's/ //g' | sed -r '/^\s*$/d' | sed -e 's/[<>]//g' -e 's/^https\?:\/\///g' | sponge /tmp/filter/whitelist.hostname
##Meta
fetch https://raw.githubusercontent.com/antonme/ipnames/refs/heads/master/dns-facebook.txt | sed -e '/REG/d' -e '/[0-9].[0-9].[0-9].[0-9]/d' -e 's/ALL .//g' -e '/ALL/d' -e '/RZD/d' -e '/[А-Я]/d' | sed '/[а-я]/d' >> /tmp/filter/whitelist.hostname
fetch https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/refs/heads/master/rule/Shadowrocket/Facebook/Facebook.list | sed -e '/USER-AGENT,/d' -e '/DOMAIN-KEYWORD/d' -e 's/ //g' | sed -r '/^\s*$/d' | sed -e '/!/d' -e '/!!/d' -e '/#/d' -e 's/DOMAIN-SUFFIX,//g' -e 's/^https\?:\/\///g' -e '/IP-CIDR/d' -e '/@/d' -e 's/full://g' -e '/:/d' -e 's/DOMAIN,//g' | sed '/IP-ASN/d' >> /tmp/filter/whitelist.hostname
##Twitch
fetch https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/refs/heads/master/rule/Shadowrocket/Twitch/Twitch.list | sed -e '/USER-AGENT,/d' -e '/DOMAIN-KEYWORD/d' -e 's/ //g' | sed -r '/^\s*$/d' | sed -e '/!/d' -e '/!!/d' -e '/#/d' -e 's/DOMAIN-SUFFIX,//g' -e 's/^https\?:\/\///g' -e '/IP-CIDR/d' -e '/@/d' -e 's/full://g' -e '/:/d' -e 's/DOMAIN,//g' | sed '/IP-ASN/d' >> /tmp/filter/whitelist.hostname
##Instagramm
fetch https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/refs/heads/master/rule/Shadowrocket/Instagram/Instagram.list | sed -e '/USER-AGENT,/d' -e '/DOMAIN-KEYWORD/d' -e 's/ //g' | sed -r '/^\s*$/d' | sed -e '/!/d' -e '/!!/d' -e '/#/d' -e 's/DOMAIN-SUFFIX,//g' -e 's/^https\?:\/\///g' -e '/IP-CIDR/d' -e '/@/d' -e 's/full://g' -e '/:/d' -e 's/DOMAIN,//g' | sed '/IP-ASN/d' >> /tmp/filter/whitelist.hostname
##Twitter
fetch https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/refs/heads/master/rule/Shadowrocket/Twitter/Twitter.list | sed -e '/USER-AGENT,/d' -e '/DOMAIN-KEYWORD/d' -e 's/ //g' | sed -r '/^\s*$/d' | sed -e '/!/d' -e '/!!/d' -e '/#/d' -e 's/DOMAIN-SUFFIX,//g' -e 's/^https\?:\/\///g' -e '/IP-CIDR/d' -e '/@/d' -e 's/full://g' -e '/:/d' -e 's/DOMAIN,//g' | sed '/IP-ASN/d' >> /tmp/filter/whitelist.hostname
##GitHub
fetch https://raw.githubusercontent.com/blackmatrix7/ios_rule_script/refs/heads/master/rule/Shadowrocket/GitHub/GitHub.list | sed -e '/USER-AGENT,/d' -e '/DOMAIN-KEYWORD/d' -e 's/ //g' | sed -r '/^\s*$/d' | sed -e '/!/d' -e '/!!/d' -e '/#/d' -e 's/DOMAIN-SUFFIX,//g' -e 's/^https\?:\/\///g' -e '/IP-CIDR/d' -e '/@/d' -e 's/full://g' -e '/:/d' -e 's/DOMAIN,//g' | sed '/IP-ASN/d' >> /tmp/filter/whitelist.hostname
#Porn Suite
fetch https://raw.githubusercontent.com/Sinfonietta/hostfiles/master/pornography-hosts | sed -e 's/127.0.0.1//g' -e 's/0.0.0.0//g' -e 's/\t//g' -e 's/ //g' | csort -u >> /tmp/filter/whitelist.hostname
#CDN Whiting list
fetch https://raw.githubusercontent.com/ShadowWhisperer/BlockLists/master/Whitelists/Whitelist | awk '{print $1}' | sed -e '/#/d' -e 's/\t//g' -e 's/ //g' | csort -u >> /tmp/filter/whitelist.hostname
echo ""

###
##Разблокировка
echo "Добавляем доп. свои хосты для разблокировки"
echo "piwik.opendesktop.org" >> /tmp/filter/whitelist.hostname #скачивание тем для KDE
echo "suggestqueries.google.com" >> /tmp/filter/whitelist.hostname #поисковые подсказки Google
echo "hl-img.peco.uodoo.com" >> /tmp/filter/whitelist.hostname #для работоспособности браузера UC Browser
echo "browser.cloud.ucweb.com" >> /tmp/filter/whitelist.hostname #для работоспособности браузера UC Browser
echo "gstaticadssl.l.google.com" >> /tmp/filter/whitelist.hostname #для корректной работы шрифтов от Google
echo "audio-ak-spotify-com.akamaized.net
wl.spotify.com
www.wl.spotify.com" >> /tmp/filter/whitelist.hostname #для корректного переключения Spotify на другое устройство
echo "stat.online.sberbank.ru" >> /tmp/filter/whitelist.hostname #для корректной работы приложения сбербанка
echo "rutracker.wiki" >> /tmp/filter/whitelist.hostname
echo "rutracker.org" >> /tmp/filter/whitelist.hostname
echo "thepiratebay.org" >> /tmp/filter/whitelist.hostname
echo "toptracker.ru" >> /tmp/filter/whitelist.hostname
echo "track24.ru" >> /tmp/filter/whitelist.hostname
echo "osm.wifly.net" >> /tmp/filter/whitelist.hostname
echo "wifly.net" >> /tmp/filter/whitelist.hostname
echo "dns.google" >> /tmp/filter/whitelist.hostname
echo "dns.nextdns.io" >> /tmp/filter/whitelist.hostname
echo "nextdns.io" >> /tmp/filter/whitelist.hostname
echo "www.bestchange.ru
bestchange.ru
www.bestchange.com
bestchange.com
www.bestchange.net
bestchange.net
moneroseeds.ae.org
moneroseeds.ae
moneroseeds.se.org
moneroseeds.ru
moneroseeds.ru.org
moneroseeds.ch
moneroseeds.ch.org" >> /tmp/filter/whitelist.hostname
echo "digiseller.ru
api.digiseller.ru" >> /tmp/filter/whitelist.hostname
echo "www.avito.ru
avito.ru
m.avito.ru
socket.avito.ru" >> /tmp/filter/whitelist.hostname
echo "cloudflareinsights.com" >> /tmp/filter/whitelist.hostname
echo "ttvnw.net
twitch.com
twitchcdn.net
k.twitchcdn.net" >> /tmp/filter/whitelist.hostname
echo "www.maxmind.com" >> /tmp/filter/whitelist.hostname
echo "maxmind.com" >> /tmp/filter/whitelist.hostname
echo "is.gd" >> /tmp/filter/whitelist.hostname #Для работы реферальной ссылки из канала в ТГ Free Steam
echo "secure.gravatar.com" >> /tmp/filter/whitelist.hostname #Для работы аватарок на GitLab
echo "googleadservices.com" >> /tmp/filter/whitelist.hostname
echo "miru.mobi" >> /tmp/filter/whitelist.hostname
echo "static.wikia.nocookie.net" >> /tmp/filter/whitelist.hostname
echo "gstatic.com" >> /tmp/filter/whitelist.hostname
echo "www.gstatic.com" >> /tmp/filter/whitelist.hostname
echo "darkreader.github.io" >> /tmp/filter/whitelist.hostname
echo "2ip.ru" >> /tmp/filter/whitelist.hostname
echo "services.fandom.com^" >> /tmp/filter/whitelist.hostname
echo "lu.api.mega.co.nz" >> /tmp/filter/whitelist.hostname
echo "g.api.mega.co.nz" >> /tmp/filter/whitelist.hostname
echo "mackeeper.com" >> /tmp/filter/whitelist.hostname
echo "ru.wix.com" >> /tmp/filter/whitelist.hostname
echo "duckdns.org" >> /tmp/filter/whitelist.hostname
echo "store.steampowered.com" >> /tmp/filter/whitelist.hostname
echo "dynv6.com" >> /tmp/filter/whitelist.hostname
echo "www.TradeInsights.net" >> /tmp/filter/whitelist.hostname #Удаление дубликата
echo "s.rbk.ru" >> /tmp/filter/whitelist.hostname
echo "cdn.cookielaw.org" >> /tmp/filter/whitelist.hostname
echo "play-fe.googleapis.com" >> /tmp/filter/whitelist.hostname #Не блокировать если заблокируешь сломаю GP в телефоне
echo "clck.yandex.ru" >> /tmp/filter/whitelist.hostname
echo "fastly.net" >> /tmp/filter/whitelist.hostname
echo "map.fastly.net" >> /tmp/filter/whitelist.hostname
echo "www.map.fastly.net" >> /tmp/filter/whitelist.hostname
echo "www.fastly.net" >> /tmp/filter/whitelist.hostname
echo "tricolor.ru" >> /tmp/filter/whitelist.hostname
##Spotify
echo "sentry.io" >> /tmp/filter/whitelist.hostname
## URL shorteners
echo "adf.ly" >> /tmp/filter/whitelist.hostname
echo "bit.ly" >> /tmp/filter/whitelist.hostname
echo "goo.gl" >> /tmp/filter/whitelist.hostname
echo "ow.ly" >> /tmp/filter/whitelist.hostname
##
echo "ads.adfox.ru" >> /tmp/filter/whitelist.hostname #Метро MT_FREE
echo "rose.ixbt.com" >> /tmp/filter/whitelist.hostname #ixbt.com (просмотр видео)
echo "tracker.opentrackr.org" >> /tmp/filter/whitelist.hostname #Торрент-трекер
echo "pp.ru" >> /tmp/filter/whitelist.hostname #Для работы репозитория
echo "expressvpn.com" >> /tmp/filter/whitelist.hostname
echo "www.expressvpn.com" >> /tmp/filter/whitelist.hostname
echo "app.appsflyer.com" >> /tmp/filter/whitelist.hostname
echo "www.app.appsflyer.com" >> /tmp/filter/whitelist.hostname

#Яндекс в белый список
echo "ya.ru
www.ya.ru
yandex.ru
ya.ru
www.yandex.ru
yastatic.net
avatars.mds.yandex.net
mds.yandex.net
yandex.net
favicon.yandex.net
mc.yandex.ru
mail.yandex.ru
music.yandex.ru
market.yandex.ru
sso.passport.yandex.ru
passport.yandex.ru" >> /tmp/filter/whitelist.hostname
#Twitch
echo "www.twitch.tv
twitch.tv" >> /tmp/filter/whitelist.hostname
#
#Twitter
echo "twitter.com
www.twitter.com
x.com" >> /tmp/filter/whitelist.hostname
#
#Google
echo "google.com
google.ru
www.google.com
www.google.ru" >> /tmp/filter/whitelist.hostname
#
#MTS
echo "api.a.mts.ru" >> /tmp/filter/whitelist.hostname
#
#Ozon
echo "www.ozon.ru
ozon.ru
finance.ozon.ru
ozone.ru
ozonusercontent.com" >> /tmp/filter/whitelist.hostname
#Schakal white list
echo "ad.admitad.com
s.click.aliexpress.com
r.mradx.net
clck.ru
sba.yandex.net
mtalk.google.com
firebaseinstallations.googleapis.com
api.recsys.opera.com
news.opera-api.com
thumbnails.opera.com
news.opera-api.com
t.paypal.com
sessions.bugsnag.com
www.googletagmanager.com
www.google-analytics.com
ssl.google-analytics.com
stats.g.doubleclick.net
firebaseremoteconfig.googleapis.com
s.youtube.com
www.youtube-nocookie.com
youtube-nocookie.com
firebaseinstallations.googleapis.com
firebaseremoteconfig.googleapis.com
mc.yandex.ru
sbbe.group-ib.ru
firebaseremoteconfig.googleapis.com
firebaseinstallations.googleapis.com
firebase-settings.crashlytics.com
stat.online.sberbank.ru
report.appmetrica.yandex.net
top-fwz1.mail.ru
rs.mail.ru
firebaseremoteconfig.googleapis.com
mc.yandex.ru
push.yandex.com
startup.mobile.yandex.net
graph.instagram.com
html-load.com
rose.ixbt.com
pagead2.googlesyndication.com
www.googletagmanager.com
wurfl.io
pagead.l.doubleclick.net
www.googleadservices.com
googleadapis.l.google.com
ads.adfox.ru
mc.yandex.ru" >> /tmp/filter/whitelist.hostname
###
###
#Чистим от киррилитиcческих доменов
#Чистим от киррилитических доменов и пробелов
sed -i -e '/[А-Я]/d' -e '/[а-я]/d' -e 's/ //g' -e '/\$/d' /tmp/filter/whitelist.hostname
sed '1d' /tmp/filter/whitelist.hostname | csort -u | sed '1d' | sponge /tmp/filter/whitelist.hostname
echo "Сливаем списки, которые в HOME... (Если есть и не пусты)"
if [[ -f /home/"$USERNAME"/whitelist.txt ]]; then
    if [[ -s /home/"$USERNAME"/whitelist.txt ]]; then
        cat /home/"$USERNAME"/whitelist.txt >> /tmp/filter/whitelist.hostname
    else
        echo "Файл пустой!"
    fi
else
    echo "Внимание файла не существует(белый список)...!"
fi

if [[ -f /home/"$USERNAME"/blacklist.txt ]]; then
    if [[ -s /home/"$USERNAME"/blacklist.txt ]]; then
        cat /home/"$USERNAME"/blacklist.txt >> /tmp/filter/unbound.hostname
    else
        echo "Файл пустой!"
    fi
else
    echo "Внимание файла не существует(черный список)...!"
fi
###
echo ""
echo "Сортируем списки..."
csort -u /tmp/filter/unbound.hostname | sponge /tmp/filter/unbound.hostname
dos2unix -q /tmp/filter/unbound.hostname
sed 's/ /\n/g' /tmp/filter/unbound.hostname \
    | sed -E \
        -e 's/ //g' \
        -e '/^\s*$/d' \
        -e 's/[<>]//g' \
        -e 's/^https?:\/\///g' \
        -e '/[А-Я]/d' \
        -e '/[а-я]/d' \
        -e 's/\t//g' \
        -e '/^!/d' \
        -e '/^!!/d' \
        -e '/\$/d' \
    | sed '1d' \
    | sponge /tmp/filter/unbound.hostname
# После разбиения/чистки строки могли потерять сортировку — сортируем перед comm
csort -u /tmp/filter/unbound.hostname | sponge /tmp/filter/unbound.hostname

csort -u /tmp/filter/whitelist.hostname | sponge /tmp/filter/whitelist.hostname
dos2unix -q /tmp/filter/whitelist.hostname
sed 's/ /\n/g' /tmp/filter/whitelist.hostname \
    | sed -E \
        -e 's/ //g' \
        -e '/^\s*$/d' \
        -e 's/[<>]//g' \
        -e 's/^https?:\/\///g' \
        -e '/[А-Я]/d' \
        -e '/[а-я]/d' \
        -e 's/\t//g' \
        -e '/^!/d' \
        -e '/^!!/d' \
        -e '/\$/d' \
    | sed '1d' \
    | sponge /tmp/filter/whitelist.hostname
csort -u /tmp/filter/whitelist.hostname | sponge /tmp/filter/whitelist.hostname

echo ""
echo "Сливаем два списка предварительно отсортируем их в новый список идёт только разница"
LC_ALL=C comm -23 /tmp/filter/unbound.hostname /tmp/filter/whitelist.hostname > /tmp/01_unbound_filters.hostname
csort -u /tmp/01_unbound_filters.hostname | sponge /tmp/01_unbound_filters.hostname
dos2unix -q /tmp/01_unbound_filters.hostname
sed 's/ /\n/g' /tmp/01_unbound_filters.hostname \
    | sed -E \
        -e 's/ //g' \
        -e '/^\s*$/d' \
        -e 's/[<>]//g' \
        -e 's/^https?:\/\///g' \
        -e '/[А-Я]/d' \
        -e '/[а-я]/d' \
        -e 's/\t//g' \
        -e '/^!/d' \
        -e '/^!!/d' \
    | sed '1d' \
    | sponge /tmp/01_unbound_filters.hostname
echo ""
#
# Удаляем строки по списку шаблонов (grep -f быстрее sed с десятками -e)
grep -v -f <(printf '%s\n' \
    'twitter.com' \
    'x.com' \
    'twitch.tv' \
    'twitch.com' \
    'twitchcdn.net' \
    'fastly.net' \
    'windows.net' \
    'cloudflareinsights.com' \
    'ttvnw.net' \
    'tinkoff.ru' \
    'ltkarta.ru' \
    'tricolor.ru' \
    '^digiseller.ru' \
    '^api.digiseller.ru' \
    'googlevideo.com' \
    'avito.ru' \
    'z-lib.id' \
    'osm.wifly.net' \
    'wifly.net' \
    'xhcdn.com'
) /tmp/01_unbound_filters.hostname | sponge /tmp/01_unbound_filters.hostname
##CDN
# Удаляем строки по списку шаблонов (grep -f быстрее sed с десятками -e)
grep -v -f <(printf '%s\n' \
    'akamaihd.net' \
    'akamaized.net' \
    'amazonaws.com' \
    'mixpanel.com' \
    'avataaars.io' \
    'azureedge.net' \
    'bootstrapcdn.com' \
    'bugsnag.com' \
    'changelog.com' \
    'paddle.com' \
    'polyfill.com' \
    'polyfill.io' \
    'cloudflare.com' \
    'cloudfront.net' \
    'jquery.com' \
    'edgesuite.net' \
    'devmate.com' \
    'dropboxstatic.com' \
    'fastly.net' \
    'fbcdn.net' \
    'soundcloud.com' \
    'fiplabcdn.com' \
    'firebaseio.com' \
    'googleapis.com' \
    'gstatic.com' \
    'gfx.ms' \
    'ggpht.com' \
    'ghbtns.com' \
    'githubusercontent.com' \
    'googleusercontent.com' \
    'googlevideo.com' \
    'gravatar.com' \
    'gvt1.com' \
    'helpscout.net' \
    'hockeyapp.net' \
    'icloud-content.com' \
    'images-amazon.com' \
    'imgix.net' \
    'intercom.io' \
    'intercomassets.com' \
    'intercomcdn.com' \
    'kxcdn.com' \
    'local.adguard.com' \
    'adguard.com' \
    'loggly.com' \
    'media-amazon.com' \
    'msecnd.net' \
    'msedge.net' \
    'notion-static.com' \
    'paddle.com' \
    'paddleapi.com' \
    'pscdn.co' \
    'pusher.com' \
    'query.yahoo.com' \
    'rackcdn.com' \
    'raw.github.com' \
    'raw.githubusercontent.com' \
    'raygun.io' \
    'replies.io' \
    'res.cloudinary.com' \
    'scdn.co' \
    'sentry.io' \
    'sndcdn.com' \
    'ssl-images-amazon.com' \
    'statuspage.io' \
    'tinyfac.es' \
    'twimg.com' \
    'typekit.net' \
    'vsassets.io' \
    'vscode-update.azurewebsites.net' \
    'ytimg.com' \
    '^yastatic.net' \
    'aviasales\.ru'
) /tmp/01_unbound_filters.hostname | sponge /tmp/01_unbound_filters.hostname
##
# Удаляем строки по списку шаблонов (grep -f быстрее sed с десятками -e)
grep -v -f <(printf '%s\n' \
    'ipv6-test\.com' \
    'cse\.google\.com' \
    'securitylab\.ru' \
    'irr\.ru' \
    'spb\.ru' \
    '||spb.ru\^' \
    'spb' \
    'github.com'
) /tmp/01_unbound_filters.hostname | sponge /tmp/01_unbound_filters.hostname
#

csort -u /tmp/01_unbound_filters.hostname | awk -F="" '{ print "0.0.0.0" " " $1}' > /etc/dnsmasq.d/hosts

echo ""
echo "Удаление загруженых листов..."
if [[ -d /tmp/filter ]]; then
    delele_dir
fi
echo ""

if [[ "$auto_reboot_service_after_upd_list" == "Y" ]] || [[ "$auto_reboot_service_after_upd_list" == "y" ]]; then
    echo -e "\e[1;33mАвтоматическая перезагрузка сервиса... \033[0m"
    systemctl -q restart dnsmasq.service
    clear && echo "" && systemctl -q status dnsmasq.service
else
    echo -e "\e[1;33mНе забудьте перезагрузить сервис dnsmasq вручную!!!! \033[0m"
fi
cp -vf /tmp/01_unbound_filters.hostname ${HOME_GITHUB}/templates/dnsmasq/dnsmasq.d/domains.host
cp -vf /etc/dnsmasq.d/hosts ${HOME_GITHUB}/templates/dnsmasq/dnsmasq.d/
count_line=$(cat ${HOME_GITHUB}/templates/dnsmasq/dnsmasq.d/domains.host | wc -l)
print_date=$(date -u +"%d %b %Y %H:%M UTC")
echo -e "!Title: Users filter you-oops-dev\n!Last modified: ${print_date}\n!Expires: 1 hours\n!Records: ${count_line}\n" | tee ${HOME_GITHUB}/ublock_origin_hosts.txt
cat /etc/dnsmasq.d/hosts >> ${HOME_GITHUB}/ublock_origin_hosts.txt
#Create list for Adblock Plus (cromite) and uBlock Origin
fetch https://raw.githubusercontent.com/eEIi0A5L/adblock_filter/master/youtube_wo_tonikaku_filter.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' > ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/kbinani/adblock-youtube-ads/master/signed.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://easylist-downloads.adblockplus.org/ruadlist+easylist.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/DandelionSprout/adfilt/master/AdGuard%20Home%20Compilation%20List/AdGuardHomeCompilationList.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://www.cromite.org/filters/badblock_lite.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://www.cromite.org/filters/ruadlist.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/uazo/cromite/refs/heads/master/tools/filters/experimental-cromite-filters.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://www.cromite.org/filters/abp-filters-anti-cv.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://www.cromite.org/filters/badmojr-1Hosts-master-Pro-adblock.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://www.cromite.org/filters/global-filters.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://www.cromite.org/filters/fanboy-notifications.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://www.cromite.org/filters/easyprivacy.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://www.i-dont-care-about-cookies.eu/abp/ | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://easylist-downloads.adblockplus.org/ruadlist-minified.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://gitlab.com/eyeo/anti-cv/abp-filters-anti-cv/-/raw/master/russian.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/pafnuty/onlineConsultantBlocker/master/online-consultant.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/duskwuff/syndicationblock/master/filters.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/DandelionSprout/adfilt/master/AntiMV3List.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/DandelionSprout/adfilt/master/stayingonbrowser/Staying%20On%20The%20Phone%20Browser | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/Spam404/lists/master/adblock-list.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://mkb2091.github.io/blockconvert/output/adblock.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://secure.fanboy.co.nz/fanboy-cookiemonster.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/caffeinewriter/DontPushMe/master/filterlist.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/Hubird-au/Adversity/master/Adversity.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/T4Tea/ADPMobileFilter/master/ADPMobileFilter.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
fetch https://raw.githubusercontent.com/Zalexanninev15/NoADS_RU/refs/heads/main/ads_list.txt | sed -e '/!/d' -e '/\[Adblock Plus/d' -e 's/ //g' | sed -r '/^\s*$/d' >> ${HOME_GITHUB}/ublock_origin_abp.temp
#
#Fixing list
# Удаляем строки по списку шаблонов (grep -f быстрее sed с десятками -e)
grep -v -f <(printf '%s\n' \
    '?action=opensearch' \
    'www.google.com/complete' \
    'google.com/complete' \
    'www.google.ru/complete' \
    'google.ru/complete' \
    'youtube\.com/api/stats' \
    'www\.youtube\.com/api/stats' \
    '||www\.youtube.com/api/stats' \
    '||youtube.com/api/stats' \
    '||www\.youtube.com/api/stats/' \
    '||youtube.com/api/stats/' \
    'dnsleaktest\.com' \
    '/matomo\.js' \
    'cse\.google\.com' \
    '||cdn2.ozone.ru\^' \
    '||xapi.ozon.ru\^' \
    '||ir-3.ozone.ru\^' \
    '||5ka.ru\^' \
    '||uptodown.com\^' \
    '||maxmind.com\^' \
    '||nowa.cc\^' \
    '||toptracker.ru\^' \
    '||tapochek.net\^' \
    '||hidemy.name\^' \
    '||ir.ozone.ru\^' \
    '||sourceforge.net\^' \
    '||sourceforge.io\^' \
    '||ipv6-test.com\^' \
    '||github.com\^' \
    '||ytimg\.com/generate_204' \
    '||i\.ytimg\.com/generate_204' \
    'PHPSESSID' \
    '/matomo.php'
) ${HOME_GITHUB}/ublock_origin_abp.temp | sponge ${HOME_GITHUB}/ublock_origin_abp.temp
#
csort -u ${HOME_GITHUB}/ublock_origin_abp.temp > ${HOME_GITHUB}/ublock_origin_abp.temp.2 && mv -f ${HOME_GITHUB}/ublock_origin_abp.temp.2 ${HOME_GITHUB}/ublock_origin_abp.temp

count_line=$(cat ${HOME_GITHUB}/ublock_origin_abp.temp | wc -l)
print_date=$(date -u +"%d %b %Y %H:%M UTC")
echo -e "!Title: Users filter you-oops-dev for ubo and abp\n!Last modified: ${print_date}\n!Expires: 1 hours\n!Records: ${count_line}\n" | tee ${HOME_GITHUB}/ublock_origin_abp.txt
cat ${HOME_GITHUB}/ublock_origin_abp.temp >> ${HOME_GITHUB}/ublock_origin_abp.txt
rm -f ${HOME_GITHUB}/ublock_origin_abp.temp
exit 0
