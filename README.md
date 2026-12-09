# icloudStore.io

"use client";

import { useState } from "react";
import {
  ShieldCheck, ShoppingBag, User, Receipt,
  LayoutDashboard, Search, Download, Menu,
  X, CreditCard, Package, LogOut, Plus,
  CheckCircle2, Clock, FileCode, Lock
} from "lucide-react";

const initialProducts = [
  {
    id: 1,
    name: "Digital Tool Pack",
    description: "Bộ tài liệu kỹ thuật số hợp pháp",
    price: 99000,
    category: "Digital Files",
    icon: FileCode
  },
  {
    id: 2,
    name: "Device Care Kit",
    description: "Tài liệu bảo vệ và chăm sóc thiết bị",
    price: 149000,
    category: "Device Care",
    icon: ShieldCheck
  },
  {
    id: 3,
    name: "Technical Guide",
    description: "Hướng dẫn kỹ thuật dành cho người dùng",
    price: 79000,
    category: "E-book",
    icon: Package
  }
];

const money = (n: number) =>
  new Intl.NumberFormat("vi-VN").format(n) + "đ";

export default function Home() {
  const [tab, setTab] = useState("store");
  const [products, setProducts] = useState(initialProducts);
  const [orders, setOrders] = useState<any[]>([]);
  const [search, setSearch] = useState("");
  const [mobileMenu, setMobileMenu] = useState(false);

  function buy(product: any) {
    const order = {
      id: "IC" + Date.now(),
      product: product.name,
      price: product.price,
      status: "Chờ thanh toán",
      date: new Date().toLocaleString("vi-VN")
    };

    setOrders(old => [order, ...old]);
    setTab("orders");
  }

  function addProduct() {
    const name = prompt("Tên sản phẩm:");
    if (!name) return;

    const price = Number(prompt("Giá sản phẩm (VNĐ):"));
    if (!price || price <= 0) return;

    setProducts(old => [...old, {
      id: Date.now(),
      name,
      description: "Sản phẩm kỹ thuật số mới",
      price,
      category: "Digital Files",
      icon: FileCode
    }]);
  }

  const nav = [
    { id: "store", label: "Cửa hàng", icon: ShoppingBag },
    { id: "orders", label: "Đơn hàng", icon: Receipt },
    { id: "account", label: "Tài khoản", icon: User },
    { id: "admin", label: "Quản trị", icon: LayoutDashboard }
  ];

  return (
    <main className="min-h-screen bg-[#080D17] text-white">
      {/* HEADER */}
      <header className="sticky top-0 z-30 border-b border-slate-800 bg-[#080D17]/95 backdrop-blur">
        <div className="mx-auto flex max-w-7xl items-center justify-between px-5 py-4">
          <button onClick={() => setTab("store")}
            className="flex items-center gap-3">
            <div className="rounded-xl bg-cyan-500/10 p-2">
              <ShieldCheck className="text-cyan-400" size={27}/>
            </div>
            <div className="text-left">
              <h1 className="text-xl font-black tracking-wide">
                iCloud <span className="text-cyan-400">Store</span>
              </h1>
              <p className="text-[9px] tracking-[3px] text-slate-500">
                DIGITAL TECHNOLOGY
              </p>
            </div>
          </button>

          <nav className="hidden gap-7 md:flex">
            {nav.map(item => (
              <button key={item.id}
                onClick={() => setTab(item.id)}
                className={`text-sm transition ${
                  tab === item.id
                    ? "text-cyan-400"
                    : "text-slate-400 hover:text-white"
                }`}>
                {item.label}
              </button>
            ))}
          </nav>

          <button onClick={() => setMobileMenu(!mobileMenu)}
            className="rounded-lg border border-slate-700 p-2 md:hidden">
            {mobileMenu ? <X/> : <Menu/>}
          </button>
        </div>

        {mobileMenu && (
          <div className="border-t border-slate-800 p-4 md:hidden">
            {nav.map(item => (
              <button key={item.id}
                onClick={() => {
                  setTab(item.id);
                  setMobileMenu(false);
                }}
                className="flex w-full gap-3 p-3 text-slate-300">
                <item.icon size={19}/> {item.label}
              </button>
            ))}
          </div>
        )}
      </header>

      <div className="mx-auto max-w-7xl px-5 py-8">

        {/* STORE */}
        {tab === "store" && (
          <>
            <section className="relative overflow-hidden rounded-3xl border border-cyan-900/40 bg-gradient-to-br from-[#10263C] via-[#0C1729] to-[#080D17] p-8 md:p-16">
              <div className="relative z-10 max-w-xl">
                <span className="rounded-full border border-cyan-500/30 bg-cyan-500/10 px-4 py-2 text-xs text-cyan-300">
                  DIGITAL PRODUCTS STORE
                </span>
                <h2 className="mt-7 text-4xl font-black leading-tight md:text-6xl">
                  YOUR DIGITAL
                  <span className="block text-cyan-400">WORLD STARTS HERE.</span>
                </h2>
                <p className="mt-5 max-w-lg text-sm leading-7 text-slate-400">
                  Kho tài liệu và sản phẩm kỹ thuật số.
                  Mua hàng nhanh chóng, quản lý đơn hàng
                  và tải xuống an toàn.
                </p>
                <button onClick={() =>
                  document.getElementById("products")?.scrollIntoView({
                    behavior: "smooth"
                  })}
                  className="mt-7 rounded-xl bg-cyan-500 px-7 py-3 font-bold text-black hover:bg-cyan-400">
                  Khám phá sản phẩm →
                </button>
              </div>
              <ShieldCheck className="absolute -right-10 top-10 h-80 w-80 text-cyan-400/5"/>
            </section>

            <section id="products" className="py-12">
              <div className="mb-7 flex flex-wrap items-center justify-between gap-4">
                <div>
                  <h2 className="text-2xl font-bold">Sản phẩm nổi bật</h2>
                  <p className="mt-2 text-sm text-slate-500">
                    Sản phẩm kỹ thuật số của iCloud Store
                  </p>
                </div>
                <div className="flex items-center gap-2 rounded-xl border border-slate-700 bg-[#101827] px-4">
                  <Search size={18} className="text-slate-500"/>
                  <input value={search}
                    onChange={e => setSearch(e.target.value)}
                    placeholder="Tìm sản phẩm..."
                    className="w-36 bg-transparent py-3 text-sm outline-none"/>
                </div>
              </div>

              <div className="grid gap-5 sm:grid-cols-2 lg:grid-cols-3">
                {products.filter(p =>
                  p.name.toLowerCase().includes(search.toLowerCase())
                ).map(product => (
                  <article key={product.id}
                    className="group rounded-2xl border border-slate-800 bg-[#101827] p-5 transition hover:-translate-y-1 hover:border-cyan-500/50">
                    <div className="flex h-32 items-center justify-center rounded-xl bg-gradient-to-br from-cyan-900/30 to-blue-900/10">
                      <product.icon size={55}
                        className="text-cyan-400"/>
                    </div>
                    <p className="mt-5 text-xs text-cyan-400">
                      {product.category}
                    </p>
                    <h3 className="mt-2 text-lg font-bold">
                      {product.name}
                    </h3>
                    <p className="mt-2 min-h-10 text-sm text-slate-500">
                      {product.description}
                    </p>
                    <div className="mt-5 flex items-center justify-between">
                      <span className="text-xl font-black text-cyan-400">
                        {money(product.price)}
                      </span>
                      <button onClick={() => buy(product)}
                        className="rounded-lg bg-cyan-500 px-4 py-2 text-sm font-bold text-black hover:bg-cyan-400">
                        Mua ngay
                      </button>
                    </div>
                  </article>
                ))}
              </div>
            </section>
          </>
        )}

        {/* ORDERS */}
        {tab === "orders" && (
          <section>
            <h2 className="text-3xl font-bold">Lịch sử đơn hàng</h2>
            <p className="mt-2 text-slate-500">
              Theo dõi giao dịch và sản phẩm đã mua
            </p>
            <div className="mt-8 overflow-x-auto rounded-2xl border border-slate-800 bg-[#101827]">
              <table className="w-full min-w-[600px] text-left text-sm">
                <thead className="border-b border-slate-800 text-slate-400">
                  <tr>
                    <th className="p-5">Mã đơn</th>
                    <th className="p-5">Sản phẩm</th>
                    <th className="p-5">Giá</th>
                    <th className="p-5">Trạng thái</th>
                  </tr>
                </thead>
                <tbody>
                  {orders.map(order => (
                    <tr key={order.id}
                      className="border-b border-slate-800">
                      <td className="p-5 text-cyan-400">{order.id}</td>
                      <td className="p-5">{order.product}</td>
                      <td className="p-5">{money(order.price)}</td>
                      <td className="p-5">
                        <span className="rounded-full bg-yellow-500/10 px-3 py-1 text-yellow-400">
                          {order.status}
                        </span>
                      </td>
                    </tr>
                  ))}
                  {orders.length === 0 && (
                    <tr><td colSpan={4}
                      className="p-10 text-center text-slate-500">
                      Bạn chưa có đơn hàng nào.
                    </td></tr>
                  )}
                </tbody>
              </table>
            </div>
          </section>
        )}

        {/* ACCOUNT */}
        {tab === "account" && (
          <section className="mx-auto max-w-xl rounded-2xl border border-slate-800 bg-[#101827] p-8">
            <div className="mx-auto flex h-20 w-20 items-center justify-center rounded-full bg-cyan-500/10">
              <User size={38} className="text-cyan-400"/>
            </div>
            <h2 className="mt-5 text-center text-2xl font-bold">
              Tài khoản khách hàng
            </h2>
            <p className="mt-2 text-center text-sm text-slate-500">
              Đăng nhập để quản lý đơn hàng và file đã mua.
            </p>
            <label className="mt-8 block text-sm">Email</label>
            <input placeholder="email@example.com"
              className="mt-2 w-full rounded-xl border border-slate-700 bg-[#080D17] p-4 outline-none focus:border-cyan-400"/>
            <label className="mt-5 block text-sm">Mật khẩu</label>
            <input type="password" placeholder="••••••••"
              className="mt-2 w-full rounded-xl border border-slate-700 bg-[#080D17] p-4 outline-none focus:border-cyan-400"/>
            <button className="mt-6 w-full rounded-xl bg-cyan-500 p-4 font-bold text-black">
              Đăng nhập
            </button>
            <p className="mt-4 text-center text-xs text-slate-500">
              Bản demo giao diện – cần tích hợp hệ thống xác thực.
            </p>
          </section>
        )}

        {/* ADMIN */}
        {tab === "admin" && (
          <section>
            <div className="flex flex-wrap items-center justify-between gap-4">
              <div>
                <h2 className="text-3xl font-bold">Admin Dashboard</h2>
                <p className="mt-2 text-sm text-slate-500">
                  Quản lý cửa hàng iCloud Store
                </p>
              </div>
              <button onClick={addProduct}
                className="flex items-center gap-2 rounded-xl bg-cyan-500 px-5 py-3 font-bold text-black">
                <Plus size={18}/> Thêm sản phẩm
              </button>
            </div>

            <div className="mt-8 grid gap-4 sm:grid-cols-3">
              {[
                ["Sản phẩm", products.length, Package],
                ["Đơn hàng", orders.length, Receipt],
                ["Đang chờ thanh toán",
                  orders.filter(o => o.status === "Chờ thanh toán").length,
                  Clock]
              ].map(([label, value, Icon]: any) => (
                <div key={label}
                  className="rounded-2xl border border-slate-800 bg-[#101827] p-6">
                  <Icon className="text-cyan-400"/>
                  <p className="mt-4 text-sm text-slate-500">{label}</p>
                  <h3 className="mt-2 text-3xl font-black">{value}</h3>
                </div>
              ))}
            </div>

            <div className="mt-8 rounded-2xl border border-slate-800 bg-[#101827] p-6">
              <h3 className="mb-5 font-bold">Quản lý sản phẩm</h3>
              {products.map(p => (
                <div key={p.id}
                  className="flex items-center justify-between border-b border-slate-800 py-4">
                  <div>
                    <p className="font-bold">{p.name}</p>
                    <p className="mt-1 text-sm text-slate-500">
                      {money(p.price)}
                    </p>
                  </div>
                  <button onClick={() =>
                    setProducts(old => old.filter(x => x.id !== p.id))}
                    className="text-sm text-red-400">
                    Xóa
                  </button>
                </div>
              ))}
            </div>
          </section>
        )}
      </div>

      <footer className="mt-16 border-t border-slate-800 px-5 py-8 text-center">
        <h3 className="font-black">iCloud <span className="text-cyan-400">Store</span></h3>
        <p className="mt-2 text-xs text-slate-500">
          Digital Products • Secure Payments • Instant Delivery
        </p>
        <p className="mt-4 text-xs text-slate-600">
          © 2026 iCloud Store. All rights reserved.
        </p>
      </footer>
    </main>
  );
}
