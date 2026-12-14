import { useEffect, useState } from "react";

export default function App() {
  const [info, setInfo] = useState(null);
  const [error, setError] = useState(null);

  useEffect(() => {
    fetch("/api/info/")
      .then((r) => {
        if (!r.ok) throw new Error(`API answered ${r.status}`);
        return r.json();
      })
      .then(setInfo)
      .catch((e) => setError(e.message));
  }, []);

  if (error) {
    return (
      <main className="shop">
        <h1>Fuchka Express</h1>
        <p className="down">Kitchen is closed: {error}</p>
      </main>
    );
  }
  if (!info) return <main className="shop"><p>Heating the tawa…</p></main>;

  return (
    <main className="shop">
      <header>
        <h1>{info.shop}</h1>
        <h2>{info.flavor}</h2>
        <p className="tagline">{info.tagline}</p>
        <p className="owner">Made by {info.owner}</p>
        <p className="served">(served from {info.served_from})</p>
      </header>

      <section className="menu">
        {info.menu.map((item) => (
          <article key={item.name} className="item">
            <div>
              <h3>{item.name}</h3>
              <p>{item.desc}</p>
            </div>
            <span className="price">৳{item.price}</span>
          </article>
        ))}
      </section>

      <footer>
        <span className="ok">● Postgres connected</span>
        <span>Visits: {info.visits}</span>
        <span>Version: {info.version}</span>
      </footer>
    </main>
  );
}
