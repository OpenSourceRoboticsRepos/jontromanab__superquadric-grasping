// Offline benchmark of the superquadric-grasping pose computation.
// Includes the UNMODIFIED src/computePose.cpp (class grasping_NLP) of the repository and runs
// it with exactly the Ipopt options used by GraspingModule::computePose() in src/main.cpp,
// on the object/hand superquadrics, constraint bounds and table plane logged by the authors
// in output/**/test_*.txt. Prints time, status, cost, constraint check and the difference
// between the recomputed pose and the pose logged in 2016-2017.
#include "/opt/superquadric-grasping/src/computePose.cpp"
#include <IpIpoptCalculatedQuantities.hpp>
#include <IpSolveStatistics.hpp>
#include <cstdio>

class BenchNLP : public grasping_NLP
{
public:
    Vector xs; double fval; Vector gv; int status;
    void finalize_solution(Ipopt::SolverReturn st, Ipopt::Index n, const Ipopt::Number *x,
                           const Ipopt::Number *z_L, const Ipopt::Number *z_U, Ipopt::Index m,
                           const Ipopt::Number *g, const Ipopt::Number *lambda,
                           Ipopt::Number obj_value, const Ipopt::IpoptData *ip_data,
                           Ipopt::IpoptCalculatedQuantities *ip_cq)
    {
        xs.resize(n); for (int i=0;i<n;i++) xs[i]=x[i];
        gv.resize(m); for (int i=0;i<m;i++) gv[i]=g[i];
        fval=obj_value; status=(int)st;
        grasping_NLP::finalize_solution(st,n,x,z_L,z_U,m,g,lambda,obj_value,ip_data,ip_cq);
    }
};

static Matrix Hof(const Vector &x6)   // position + ZYZ euler -> 4x4 (same as computePose.cpp)
{
    Vector e(3); e[0]=x6[3]; e[1]=x6[4]; e[2]=x6[5];
    Matrix H=euler2dcm(e);
    H(0,3)=x6[0]; H(1,3)=x6[1]; H(2,3)=x6[2];
    return H;
}

static double rotAngle(const Matrix &A, const Matrix &B)
{
    Matrix R=A.submatrix(0,2,0,2).transposed()*B.submatrix(0,2,0,2);
    double c=(R(0,0)+R(1,1)+R(2,2)-1.0)/2.0;
    c=std::max(-1.0,std::min(1.0,c));
    return acos(c)*180.0/M_PI;
}

int main(int argc, char *argv[])
{
    // argv[1]: trials file (from parse_trials.py); argv[2]: config.ini of the repo
    if (argc<3) { fprintf(stderr,"usage: %s trials.txt config.ini\n",argv[0]); return 1; }
    yarp::os::Network::init();   // not needed for math, keeps yarp happy
    ResourceFinder base; base.setVerbose(false);
    const char *a0[]={"bench","--from",argv[2]};
    base.configure(3,(char**)a0);

    double tol=base.check("tol",Value(1e-3)).asDouble();
    double ctol=base.check("constr_tol",Value(1e-2)).asDouble();
    string mu=base.check("mu_strategy",Value("monotone")).asString();
    string scal=base.check("nlp_scaling_method",Value("none")).asString();
    int npts=base.check("pointshand",Value(48)).asInt();
    bool noderiv=(::getenv("NO_DERIV_TEST")!=NULL);

    std::ifstream in(argv[1]); string line;
    printf("trial side status iters t_s t_logged_s cost cost_logged constr_ok constr_ok_logged dpos_mm drot_deg\n");
    while (std::getline(in,line))
    {
        std::istringstream ss(line); string name, side; ss>>name>>side;
        Vector hand(11), obj(11), plane(4), lsol(6), lpose(6); double bc[12], tlog;
        for (int i=0;i<11;i++) ss>>hand[i];
        for (int i=0;i<11;i++) ss>>obj[i];
        for (int i=0;i<12;i++) ss>>bc[i];
        for (int i=0;i<4;i++) ss>>plane[i];
        for (int i=0;i<6;i++) ss>>lsol[i];
        for (int i=0;i<6;i++) ss>>lpose[i];
        ss>>tlog;

        // per-trial ResourceFinder: repo config.ini + logged constraint bounds and plane
        string ini="/tmp/trial.ini";
        {
            // overrides first: anything appended after the config's [sections] would land in a group
            std::ifstream cin_(argv[2]); std::ofstream o(ini.c_str()); string l;
            o<<"bounds_constr_"<<side<<"_l (";
            for (int i=0;i<6;i++) o<<bc[2*i]<<(i<5?" ":")\n");
            o<<"bounds_constr_"<<side<<"_u (";
            for (int i=0;i<6;i++) o<<bc[2*i+1]<<(i<5?" ":")\n");
            o<<"plane ("<<plane[0]<<" "<<plane[1]<<" "<<plane[2]<<" "<<plane[3]<<")\n";
            // optional override of the variable bounds (the logged experiments used other bounds
            // than the shipped config.ini, whose z >= -0.1 excludes objects lying at z ~ -0.18)
            const char *bl=::getenv("BOUNDS_L"), *bu=::getenv("BOUNDS_U");
            if (bl) o<<"bounds_"<<side<<"_l ("<<bl<<")\n";
            if (bu) o<<"bounds_"<<side<<"_u ("<<bu<<")\n";
            while (std::getline(cin_,l))
                if (l.find("bounds_constr_")!=0 && l.find("plane")!=0 &&
                    !(::getenv("BOUNDS_L") && l.find("bounds_"+side+"_l")==0) &&
                    !(::getenv("BOUNDS_U") && l.find("bounds_"+side+"_u")==0)) o<<l<<"\n";
        }
        ResourceFinder rf; rf.setVerbose(false);
        const char *a[]={"bench","--from",ini.c_str()};
        rf.configure(3,(char**)a);

        // identical to GraspingModule::computePose()
        Ipopt::SmartPtr<Ipopt::IpoptApplication> app=new Ipopt::IpoptApplication;
        app->Options()->SetNumericValue("tol",tol);
        app->Options()->SetNumericValue("constr_viol_tol",ctol);
        app->Options()->SetIntegerValue("acceptable_iter",0);
        app->Options()->SetStringValue("mu_strategy",mu);
        app->Options()->SetIntegerValue("max_iter",100000000);
        app->Options()->SetStringValue("nlp_scaling_method",scal);
        app->Options()->SetStringValue("hessian_approximation","limited-memory");
        if (!noderiv)
        {
            app->Options()->SetStringValue("derivative_test","first-order");
            app->Options()->SetStringValue("derivative_test_print_all","yes");
        }
        app->Options()->SetStringValue("output_file","/tmp/ipopt_"+side+".out");
        app->Options()->SetIntegerValue("print_level",0);
        app->Initialize();

        Vector disp(3,0.0);
        double t0=Time::now();
        Ipopt::SmartPtr<BenchNLP> nlp=new BenchNLP;
        Vector h=hand;
        nlp->init(obj,h,npts,side);
        nlp->configure(&rf,side,disp);
        Ipopt::ApplicationReturnStatus st=app->OptimizeTNLP(GetRawPtr(nlp));
        double t=Time::now()-t0;
        int iters=Ipopt::IsValid(app->Statistics())?app->Statistics()->IterationCount():-1;

        // constraint check of our solution
        auto check=[&](const Vector &g){ bool ok=true;
            for (int i=0;i<6;i++) if (g[i]<bc[2*i]-1e-3 || g[i]>bc[2*i+1]+1e-3) ok=false; return ok; };
        bool ok=(nlp->gv.size()==6)?check(nlp->gv):false;

        // logged solution: H position + dcm2euler(H^T) -> recover optimisation variable x
        Vector e(3); e[0]=lsol[3]; e[1]=lsol[4]; e[2]=lsol[5];
        Matrix HL=euler2dcm(e).transposed(); HL(0,3)=lsol[0]; HL(1,3)=lsol[1]; HL(2,3)=lsol[2];
        Vector he(3); he[0]=h[8]; he[1]=h[9]; he[2]=h[10];
        Matrix Hh=euler2dcm(he); Hh(0,3)=h[5]; Hh(1,3)=h[6]; Hh(2,3)=h[7];
        Matrix Hinv=eye(4,4); Matrix Rt=Hh.submatrix(0,2,0,2).transposed();
        Hinv.setSubmatrix(Rt,0,0); Hinv.setSubcol(-1.0*(Rt*Hh.getCol(3).subVector(0,2)),0,3);
        Matrix HxL=HL*Hinv;
        Vector xl(6); xl.setSubvector(0,HxL.getCol(3).subVector(0,2));
        xl.setSubvector(3,dcm2euler(HxL));
        double fl; Ipopt::Number gl[6];
        nlp->eval_f(6,xl.data(),true,fl);
        nlp->eval_g(6,xl.data(),true,6,gl);
        Vector glv(6); for (int i=0;i<6;i++) glv[i]=gl[i];
        bool okl=check(glv);

        double dpos=-1, drot=-1;
        if (nlp->solution.size()==6)
        {
            Vector s=nlp->solution;
            Vector es(3); es[0]=s[3]; es[1]=s[4]; es[2]=s[5];
            Matrix HS=euler2dcm(es).transposed(); HS(0,3)=s[0]; HS(1,3)=s[1]; HS(2,3)=s[2];
            dpos=1000.0*norm(HS.getCol(3).subVector(0,2)-HL.getCol(3).subVector(0,2));
            drot=rotAngle(HS,HL);
        }
        printf("%s %s %d %d %.3f %.3f %.3e %.3e %d %d %.1f %.1f\n",name.c_str(),side.c_str(),(int)st,iters,
               t,tlog,(st==Ipopt::Solve_Succeeded)?nlp->fval:NAN,fl,ok?1:0,okl?1:0,dpos,drot);
        fflush(stdout);
    }
    yarp::os::Network::fini();
    return 0;
}
