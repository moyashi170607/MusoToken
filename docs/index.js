let add_button = document.getElementById("add_button");
let status_p = document.getElementById("status_p")

const TOKEN_ADDRESS = "0x0000000000000000000000000000000000000000";

const CHAINS = {
    polygon: {
        chainId: "0x89", // 137
        chainName: "Polygon Mainnet",
        nativeCurrency: { name: "POL", symbol: "POL", decimals: 18 },
        rpcUrls: ["https://polygon-bor-rpc.publicnode.com"],
        blockExplorerUrls: ["https://polygonscan.com"],
    }
}

const CHAIN = CHAINS.polygon;

const IMAGE_URL = new URL("./img/muso_token.png", location.href).href;

const TOKEN = {
    address: TOKEN_ADDRESS,
    symbol: "MUSO",   // コントラクトの symbol() と一致させる
    decimals: 18,    // コントラクトの decimals() と一致させる
    image: IMAGE_URL,
};

const IS_MOBILE = /Android|iPhone|iPad|iPod/i.test(navigator.userAgent)
    || (navigator.maxTouchPoints > 1 && /Macintosh/.test(navigator.userAgent)); // iPadOS は Mac を名乗る

const METAMASK_DEEPLINK = `https://link.metamask.io/dapp/${location.host}${location.pathname}${location.search}`;



// MetaMask を目的のネットワークに切り替える。未登録なら追加する
async function ensureChain() {
    const current = await ethereum.request({ method: "eth_chainId" });
    if (current === CHAIN.chainId) return;
    try {
        await ethereum.request({
            method: "wallet_switchEthereumChain",
            params: [{ chainId: CHAIN.chainId }],
        });
    } catch (err) {
        if (err.code === 4902) { // MetaMask にそのネットワークが無い
            await ethereum.request({ method: "wallet_addEthereumChain", params: [CHAIN] });
        } else {
            throw err;
        }
    }
}

async function addToken() {
    if (!window.ethereum) {
        if (IS_MOBILE) {
            // アプリが入っていれば MetaMask が開き、入っていなければストアに飛ぶ
            location.href = METAMASK_DEEPLINK;
            return;
        }
        status_p.textContent = "MetaMask が見つかりません。拡張機能を入れたブラウザで開いてください。";
        return;
    }

    add_button.disabled = true;
    try {
        status_p.textContent = "MetaMask に接続中…";
        await ethereum.request({ method: "eth_requestAccounts" });

        status_p.textContent = `${CHAIN.chainName} に切り替え中…`;
        await ensureChain();

        status_p.textContent = "MetaMask で「トークンを追加」を承認してください";
        const added = await ethereum.request({
            method: "wallet_watchAsset",
            params: { type: "ERC20", options: TOKEN },
        });
        status_p.textContent = added ? "追加しました" : "キャンセルされました";
    } catch (err) {
        status_p.textContent = err.code === 4001
            ? "キャンセルされました"
            : `エラー: ${err.message ?? err}`;
    } finally {
        add_button.disabled = false;
    }
}