#include "../src/traffic.h"
#include <QTemporaryDir>
#include <cstdlib>
#include <iostream>

static int checks=0;
static void check(bool valid,const char* message){
    if(!valid){std::cerr<<"FAIL "<<message<<'\n';std::exit(1);}
    ++checks;
}
int main(){
    QTemporaryDir tmp;
    check(tmp.isValid(),"fixture");
    const auto path=tmp.path()+"/";
    auto write=[&](QString key,quint64 n){
        QFile f(path+key+"_bytes");
        if(!f.open(QIODevice::WriteOnly) || f.write(QByteArray::number(n)+"\n")<0)std::exit(2);
    };
    TrafficHistory a,b;
    auto points=[&](qint64 t){return a.frame(t).value("points").toList();};
    write("rx",100);write("tx",100);
    a.sample(0,path);
    check(points(0).isEmpty(),"baseline is not a fabricated sample");
    write("rx",119);write("tx",132);
    a.sample(1000,path);
    check(points(1000).size()==1 && points(1000).first().toDouble()==51,"first interval");
    check(a.frame(1000)["rxRate"].toDouble()==19 && a.frame(1000)["txRate"].toDouble()==32,"low rates");
    check(b.frame(1000).isEmpty(),"tunnel isolation");
    a.inspect(1200,1000,1000);
    check(points(1200).first().toDouble()==51,"overlapping inspect");
    a.sample(2000,path);
    check(points(2000).size()==2 && points(2000).last().toDouble()==0,"idle");
    write("rx",129);write("tx",137);
    a.sample(2500,path);
    check(points(2500).last().toDouble()==30,"elapsed time");
    a.sample(9000,path);
    check(points(9000).size()==3,"ignore gap on re-entry");
    write("rx",2);write("tx",3);a.sample(10000,path);
    check(points(10000).isEmpty(),"counter reset");
    QFile::remove(path+"rx_bytes");
    a.sample(11000,path);a.inspect(11000,4,7);
    check(points(11000).size()==1 && points(11000).last().toDouble()==11,"fallback");
    for(int i=1;i<=60;++i)a.inspect(11000+i*1000,i,2);
    check(points(71000).size()==40 && points(71000).first().toDouble()==23,"bounded history");
    check(points(132000).isEmpty(),"old history expires");
    a.inspect(133000,0,1);
    check(points(133000).size()==1,"clean resume");
    std::cout<<checks<<" traffic checks PASS\n";
}
